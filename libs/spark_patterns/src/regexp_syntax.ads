--  The regular grammar has neither anchors nor counted repeats. The
--  filename grammar changes operators, including the meaning of '?'.
with Pattern_Bytes; use Pattern_Bytes;

package Regexp_Syntax
  with SPARK_Mode, Pure, Always_Terminates
is
   type Kind is (Letter, Open, Bar, Close);
   type Multiplier is (Once, Maybe, Star, Plus);
   type Symbol is record
      Op     : Kind;
      Repeat : Multiplier;
      Bytes  : Byte_Set;
   end record;
   type Symbols is array (Positive range <>) of Symbol;
   --  Substitution of a code array includes both bounds. Physical offsets
   --  are part of the position model.
   function Equal_Symbols (X, Y : Symbol) return Boolean
   is (X.Op = Y.Op
       and X.Repeat = Y.Repeat
       and Pattern_Bytes.Identical (X.Bytes, Y.Bytes))
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);
   function Same_Code (X, Y : Symbols) return Boolean
   is (X'First = Y'First
       and then X'Last = Y'Last
       and then (for all I in X'Range => Equal_Symbols (X (I), Y (I))))
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   type Sentence (Capacity : Natural) is record
      Valid  : Boolean;
      Length : Natural;
      Code   : Symbols (1 .. Capacity);
   end record;

   --  A cursor denotes a prefix of the source. Its depth counts open
   --  groups. After_Item distinguishes an empty term from a complete one.
   type Cursor is record
      Offset, Depth : Natural := 0;
      After_Item    : Boolean := False;
      Error         : Boolean := False;
   end record;
   type Lexeme is record
      Item : Symbol;
      Tail : Cursor;
   end record;
   function Initial return Cursor
   is ((others => <>));

   function Scan
     (Pattern : String; Glob, Sensitive : Boolean; C : Cursor) return Lexeme
   with
     Pre  => C.Offset < Pattern'Length and C.Depth <= C.Offset and not C.Error,
     Post =>
       Scan'Result.Tail.Offset > C.Offset
       and then Scan'Result.Tail.Offset <= Pattern'Length
       and then Scan'Result.Tail.Depth <= Scan'Result.Tail.Offset;
   pragma
     Postcondition
       (Static =>
          (if not Scan'Result.Tail.Error
           then
             Scan'Result.Tail.Depth
             = (case Scan'Result.Item.Op is
                  when Open   => C.Depth + 1,
                  when Close  => C.Depth - 1,
                  when others => C.Depth)));

   function Prefix
     (Pattern : String; Glob, Sensitive : Boolean; N : Natural) return Cursor
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => N),
     Post               =>
       Prefix'Result.Offset <= Pattern'Length
       and then Prefix'Result.Depth <= Prefix'Result.Offset
       and then (if Prefix'Result.Offset < Pattern'Length
                   and then not Prefix'Result.Error
                 then Prefix'Result.Offset >= N);

   function Finished
     (C : Cursor; Size : Natural; Glob : Boolean) return Boolean
   is (not C.Error
       and C.Offset = Size
       and C.Depth = 0
       and (Glob or C.After_Item or Size = 0));

   function Legal (Pattern : String; Glob, Sensitive : Boolean) return Boolean
   is (Finished
         (Prefix (Pattern, Glob, Sensitive, Pattern'Length),
          Pattern'Length,
          Glob))
   with Ghost => Static;

   --  The source denotes one token per successful lexical step.
   --  Offset is a byte index, so the token count can be smaller.
   function Reading
     (Pattern : String; Glob, Sensitive : Boolean) return Symbols
   with
     Ghost => Static,
     Pre   => Legal (Pattern, Glob, Sensitive),
     Post  =>
       Reading'Result'First = 1
       and then Reading'Result'Last in 0 .. Pattern'Length;

   function Derived
     (Pattern : String; Glob, Sensitive : Boolean; Code : Symbols)
      return Boolean
   with Ghost => Static, Pre => Code'First = 1;

   function Stream (W : Sentence) return Symbols
   is (W.Code (1 .. W.Length))
   with Ghost => Static, Pre => W.Length <= W.Capacity;

   --  Conversely the grammar judgment has just one such stream.
   procedure Lemma_Reading
     (Pattern : String; Glob, Sensitive : Boolean; Code : Symbols)
   with
     Ghost => Static,
     Pre   =>
       Code'First = 1
       and then Code'Last in 0 .. Pattern'Length
       and then Legal (Pattern, Glob, Sensitive)
       and then Derived (Pattern, Glob, Sensitive, Code),
     Post  => Same_Code (Code, Reading (Pattern, Glob, Sensitive));

   function Parse (Pattern : String; Glob, Sensitive : Boolean) return Sentence
   with
     Post =>
       Parse'Result.Capacity = Pattern'Length
       and then Parse'Result.Length <= Pattern'Length;
   pragma
     Postcondition
       (Static =>
          Parse'Result.Valid = Legal (Pattern, Glob, Sensitive)
          and then (if Parse'Result.Valid
                    then
                      Derived
                        (Pattern,
                         Glob,
                         Sensitive,
                         Parse'Result.Code (1 .. Parse'Result.Length))));
end Regexp_Syntax;
