--  Regpat uses ordered alternation, captures and backreferences, so a
--  token retains its multiplier and its choice of search direction.
with Pattern_Bytes; use Pattern_Bytes;

package Regpat_Syntax
  with SPARK_Mode, Pure, Always_Terminates
is
   Max_Code   : constant := 32_767;
   Max_Groups : constant := 255;
   Max_Repeat : constant := 32_767;
   Unlimited  : constant := Max_Repeat + 1;
   subtype Copies is Natural range 0 .. Unlimited;
   subtype Group_Number is Natural range 0 .. Max_Groups;
   type Multiplier is record
      Low  : Natural range 0 .. Max_Repeat := 1;
      High : Copies := 1;
      Lazy : Boolean := False;
   end record;
   function Once return Multiplier
   is ((others => <>));

   type Opcode is
     (Literal,
      Dot,
      Class,
      Digit,
      Not_Digit,
      Space,
      Not_Space,
      Word,
      Not_Word,
      Begin_Line,
      End_Line,
      Begin_Data,
      End_Data,
      Boundary,
      Not_Boundary,
      Reference,
      Open,
      Close,
      Bar);
   type Instruction is record
      Op     : Opcode := Literal;
      Arg    : Character := ASCII.NUL;
      Repeat : Multiplier;
   end record;
   --  OPEN's argument is its capture number, zero for a (?:...) group.
   --  A group's multiplier belongs to CLOSE. CLASS has a separate bitmap.
   type Token is record
      Head  : Instruction;
      Bytes : Byte_Set := Empty;
   end record;

   function Plain (H : Instruction) return Boolean
   is (H.Op = Literal and H.Arg >= ' ' and H.Repeat = Once)
   with Inline;
   --  The six common multipliers have a single prefix byte. Other
   --  bounds occupy four more bytes. A bare atom needs no prefix.
   function Short (Q : Multiplier) return Boolean
   is ((Q.High = Unlimited and Q.Low <= 1) or (Q.High = 1 and Q.Low = 0))
   with Inline;

   function Prefix_Size (Q : Multiplier) return Natural
   is (if Q = Once then 0 elsif Short (Q) then 1 else 5)
   with Inline;

   function Header_Size (H : Instruction) return Positive
   is (if Plain (H)
       then 1
       else
         Prefix_Size (H.Repeat)
         + (if H.Op in Literal | Open | Reference then 2 else 1))
   with Inline, Post => Header_Size'Result <= 7;
   function Cost (H : Instruction) return Positive
   is (Header_Size (H) + (if H.Op = Class then 32 else 0))
   with Inline, Post => Cost'Result <= 39;

   subtype Address_Depth is Natural range 0 .. Max_Code;
   type Cursor is record
      Offset, Depth, Steps : Natural := 0;
      Peak                 : Address_Depth := 0;
      Count                : Group_Number := 0;
      Used                 : Natural range 0 .. Max_Code := 0;
      Alternation, Error   : Boolean := False;
   end record;
   function Start return Cursor
   is ((others => <>));
   type Lexeme is record
      Item : Token;
      Tail : Cursor;
   end record;

   --  A literal outside the control range is its own instruction.
   --  Exclude any possible quantifier, including a curly opener whose
   --  meaning still depends on subsequent digits.
   function Simple (Pattern : String; C : Cursor) return Boolean
   is (C.Used < Max_Code
       and then C.Depth <= C.Peak
       and then Byte (Pattern, C.Offset) >= ' '
       and then Byte (Pattern, C.Offset)
                not in '*'
                     | '+'
                     | '?'
                     | '|'
                     | '('
                     | ')'
                     | '^'
                     | '$'
                     | '.'
                     | '['
                     | '\'
                     | '{'
       and then (C.Offset + 1 = Pattern'Length
                 or else Byte (Pattern, C.Offset + 1)
                         not in '*' | '+' | '?' | '{'))
   with Pre => C.Offset < Pattern'Length, Inline;

   function Direct (C : Cursor) return Cursor
   is ((C
        with delta
          Offset => C.Offset + 1,
          Steps  => C.Steps + 1,
          Used   => C.Used + 1))
   with
     Inline,
     Pre =>
       C.Offset < Natural'Last and C.Steps <= C.Offset and C.Used < Max_Code;

   function Quoted (C : Character) return Boolean
   is (C
       in '\'
        | '('
        | ')'
        | '['
        | ']'
        | '{'
        | '}'
        | '.'
        | '*'
        | '+'
        | '?'
        | '^'
        | '$'
        | '|')
   with Inline;

   --  A unit produced by Quote, with no following multiplier. This
   --  covers both the plain path and the escape path through Scan.
   function Last_Byte (Pattern : String; Pos : Natural) return Natural
   is (if Byte (Pattern, Pos) = '\' then Pos + 1 else Pos)
   with Ghost => Static, Pre => Pos < Pattern'Length;

   function Is_Literal (Pattern : String; Pos : Natural) return Boolean
   is (declare
         K : constant Natural := Last_Byte (Pattern, Pos);
       begin
         K < Pattern'Length
         and then Byte (Pattern, K) /= ASCII.NUL
         and then Quoted (Byte (Pattern, K)) = (K /= Pos)
         and then (K + 1 = Pattern'Length
                   or else Byte (Pattern, K + 1) not in '*' | '+' | '?' | '{'))
   with Ghost => Static, Pre => Pos < Pattern'Length;

   function Scan
     (Pattern : String; Caseless : Boolean; C : Cursor) return Lexeme
   with
     Pre  =>
       C.Offset < Pattern'Length
       and C.Depth <= C.Offset
       and C.Steps <= C.Offset
       and C.Depth <= C.Used
       and not C.Error,
     Post =>
       Scan'Result.Tail.Offset in C.Offset + 1 .. Pattern'Length
       and then Scan'Result.Tail.Depth <= Scan'Result.Tail.Offset
       and then Scan'Result.Tail.Depth <= Scan'Result.Tail.Used
       and then Scan'Result.Tail.Steps = C.Steps + 1
       and then (if not Scan'Result.Tail.Error
                 then
                   Scan'Result.Tail.Used
                   = C.Used + Cost (Scan'Result.Item.Head)
                   and then Scan'Result.Tail.Peak
                            = Natural'Max (C.Peak, Scan'Result.Tail.Depth)
                   and then Scan'Result.Item.Head.Repeat.Low
                            <= Scan'Result.Item.Head.Repeat.High
                   and then (if Scan'Result.Item.Head.Op
                                not in Literal | Open | Reference
                             then Scan'Result.Item.Head.Arg = ASCII.NUL));

   pragma
     Postcondition
       (Static =>
          (declare
             T : constant Cursor := Scan'Result.Tail;
             H : constant Instruction := Scan'Result.Item.Head;
           begin
             (if not T.Error
              then
                T.Alternation = (C.Alternation or H.Op = Bar)
                and then T.Depth
                         = (case H.Op is
                              when Open   => C.Depth + 1,
                              when Close  => C.Depth - 1,
                              when others => C.Depth)
                and then (if H.Op = Open and then H.Arg /= ASCII.NUL
                          then
                            T.Count = C.Count + 1
                            and then T.Count = Character'Pos (H.Arg)
                          else T.Count = C.Count)
                and then (if H.Op in Open | Bar then H.Repeat = Once))));
   pragma
     Postcondition
       (Static =>
          (if Simple (Pattern, C)
           then
             Scan'Result.Tail = Direct (C)
             and then Scan'Result.Item.Head
                      = (Literal,
                         Fold (Byte (Pattern, C.Offset), Caseless),
                         Once)
             and then Plain (Scan'Result.Item.Head)));

   pragma
     Postcondition
       (Static =>
          (if not Caseless and then Is_Literal (Pattern, C.Offset)
           then
             (declare
                K : constant Natural := Last_Byte (Pattern, C.Offset);
                H : constant Instruction := (Literal, Byte (Pattern, K), Once);
              begin
                (if C.Used <= Max_Code - Cost (H)
                 then
                   not Scan'Result.Tail.Error
                   and then Scan'Result.Tail.Offset = K + 1
                   and then Scan'Result.Item.Head = H
                 else Scan'Result.Tail.Error))));

   function Prefix
     (Pattern : String; Caseless : Boolean; N : Natural) return Cursor
   is (if N = 0
       then Start
       else
         (declare
            C : constant Cursor := Prefix (Pattern, Caseless, N - 1);
          begin
            (if C.Error or C.Offset = Pattern'Length
             then C
             else Scan (Pattern, Caseless, C).Tail)))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => N),
     Post               =>
       Prefix'Result.Offset <= Pattern'Length
       and then Prefix'Result.Depth <= Prefix'Result.Offset
       and then Prefix'Result.Steps <= Prefix'Result.Offset
       and then Prefix'Result.Depth <= Prefix'Result.Used
       and then (if Prefix'Result.Offset < Pattern'Length
                   and then not Prefix'Result.Error
                 then Prefix'Result.Offset >= N);

   function Complete (C : Cursor) return Boolean
   is (not C.Error and C.Depth = 0);
   function Legal (Pattern : String; Caseless : Boolean) return Boolean
   is (Complete (Prefix (Pattern, Caseless, Pattern'Length)))
   with Ghost => Static;

   function Required (C : Cursor) return Positive
   is (Positive'Max (1, C.Used))
   with Post => Required'Result <= Max_Code;
   --  Zero is reserved for Never_Match and size queries. A compiled
   --  empty expression is a valid matcher.
end Regpat_Syntax;
