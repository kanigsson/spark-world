--  Byte alphabets and the bracket sublanguage used by both parsers.
--  All cursors are the number of bytes to the left of the current byte.

with Ada.Characters.Handling;

package Pattern_Bytes
  with SPARK_Mode, Pure, Always_Terminates
is
   package Latin renames Ada.Characters.Handling;

   type Dialect is (Regular, Glob, Perl);
   --  The matcher stores a class verbatim as 32 bytes. A bit is
   --  addressed explicitly, independently of the target's bit order.
   type Byte_Value is mod 256 with Size => 8;
   subtype Block is Natural range 0 .. 31;
   type Byte_Set is array (Block) of Byte_Value;
   function Identical (X, Y : Byte_Set) return Boolean
   is (X = Y)
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);
   Empty : constant Byte_Set := [others => 0];
   Full  : constant Byte_Set := [others => Byte_Value'Last];

   function Part (C : Character) return Block
   is (Character'Pos (C) / 8)
   with Inline;
   function Mask (C : Character) return Byte_Value
   is (2**(Character'Pos (C) mod 8))
   with Inline;
   function Contains (Set : Byte_Set; C : Character) return Boolean
   is ((Set (Part (C)) and Mask (C)) /= 0)
   with Inline;

   function "or" (L, R : Byte_Set) return Byte_Set
   is ([for B in Block => L (B) or R (B)])
   with
     Inline,
     Post =>
       (Static =>
          (for all C in Character =>
             Contains ("or"'Result, C)
             = (Contains (L, C) or Contains (R, C))));

   function "not" (S : Byte_Set) return Byte_Set
   is ([for B in Block => not S (B)])
   with
     Inline,
     Post =>
       (Static =>
          (for all C in Character =>
             Contains ("not"'Result, C) /= Contains (S, C)));

   function Byte (S : String; Pos : Natural) return Character
   is (S (S'First + Pos))
   with Pre => Pos < S'Length, Inline;

   function Fold (C : Character; Caseless : Boolean) return Character
   is (if Caseless then Latin.To_Lower (C) else C)
   with Inline;

   function Single (C : Character; Caseless : Boolean) return Byte_Set
   with
     Post =>
       (Static =>
          (for all B in Character =>
             Contains (Single'Result, B)
             = (Fold (B, Caseless) = Fold (C, Caseless))));

   function Word (C : Character) return Boolean
   is (Latin.Is_Alphanumeric (C) or else C = '_')
   with Inline;
   function Space (C : Character) return Boolean
   is (C = ' ' or else C in ASCII.HT .. ASCII.CR)
   with Inline;
   function Printable (C : Character) return Boolean
   is (C in ' ' .. '~' or else C in ASCII.HT .. ASCII.CR);
   function Escape (C : Character) return Character
   is (case C is
         when 'n'    => ASCII.LF,
         when 'r'    => ASCII.CR,
         when 't'    => ASCII.HT,
         when 'e'    => ASCII.ESC,
         when 'a'    => ASCII.BEL,
         when 'f'    => ASCII.FF,
         when others => C);

   type Named_Set is
     (Alnum,
      Alpha,
      US_ASCII,
      Cntrl,
      Digit,
      Graph,
      Lower,
      Print,
      Punct,
      Spaces,
      Upper,
      Xdigit);
   function Member (Name : Named_Set; C : Character) return Boolean
   is (case Name is
         when Alnum    => Word (C),
         when Alpha    => Latin.Is_Letter (C),
         when US_ASCII => Character'Pos (C) < 128,
         when Cntrl    => Latin.Is_Control (C),
         when Digit    => C in '0' .. '9',
         when Graph    => Latin.Is_Graphic (C),
         when Lower    => Latin.Is_Lower (C),
         when Print    => Printable (C),
         when Punct    => Printable (C) and not Space (C) and not Word (C),
         when Spaces   => Space (C),
         when Upper    => Latin.Is_Upper (C),
         when Xdigit   => Latin.Is_Hexadecimal_Digit (C));

   subtype Shortcut is Character
   with Static_Predicate => Shortcut in 'w' | 'W' | 'd' | 'D' | 's' | 'S';
   function Set_Name (C : Shortcut) return Named_Set
   is (case C is
         when 'w' | 'W' => Alnum,
         when 'd' | 'D' => Digit,
         when 's' | 'S' => Spaces);

   type Bracket is record
      After : Natural;
      Bytes : Byte_Set;
   end record;
   Invalid : constant Bracket := (0, [others => 0]);
   function Finish
     (S : String; Pos : Natural; Mode : Dialect; Caseless : Boolean)
      return Natural
   with Ghost => Static, Pre => Pos < S'Length and then Byte (S, Pos) = '[';
   function In_Class
     (S        : String;
      Pos      : Natural;
      Mode     : Dialect;
      Caseless : Boolean;
      C        : Character) return Boolean
   with Ghost => Static, Pre => Pos < S'Length and then Byte (S, Pos) = '[';

   --  Read at '['. After = 0 signals a malformed character class.
   function Read
     (S : String; Pos : Natural; Mode : Dialect; Caseless : Boolean)
      return Bracket
   with
     Pre  => Pos < S'Length and then Byte (S, Pos) = '[',
     Post =>
       Read'Result.After = 0
       or else (Read'Result.After > Pos
                and then Read'Result.After <= S'Length
                and then Byte (S, Read'Result.After - 1) = ']');
   pragma
     Postcondition
       (Static =>
          Read'Result.After = Finish (S, Pos, Mode, Caseless)
          and then (for all C in Character =>
                      Contains (Read'Result.Bytes, C)
                      = In_Class (S, Pos, Mode, Caseless, C)));
end Pattern_Bytes;
