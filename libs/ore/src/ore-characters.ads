--  ASCII byte predicates and digit conversions. Non-ASCII bytes are data.

package Ore.Characters
  with Pure, SPARK_Mode, Always_Terminates
is
   function Is_ASCII (C : Character) return Boolean
   is (C <= ASCII.DEL);
   function Is_Control (C : Character) return Boolean
   is (C < ' ' or else C = ASCII.DEL);
   function Is_Space (C : Character) return Boolean
   is (C = ' ' or else C in ASCII.HT .. ASCII.CR);
   function Is_Printable (C : Character) return Boolean
   is (C in ' ' .. '~');
   function Is_Letter (C : Character) return Boolean
   is (C in 'A' .. 'Z' | 'a' .. 'z');
   function Is_Digit (C : Character) return Boolean
   is (C in '0' .. '9');
   function Is_Hex (C : Character) return Boolean
   is (C in '0' .. '9' | 'a' .. 'f' | 'A' .. 'F');

   subtype Radix is Positive range 2 .. 36;
   subtype Digit_Code is Natural range 0 .. Radix'Last - 1;
   subtype Code is Integer range -1 .. Digit_Code'Last;

   --  Both letter cases denote 10 .. 35. A non-digit or a digit outside
   --  the selected base returns -1.
   function Value (C : Character; Base : Radix := 10) return Code
   is (declare
         N : constant Code :=
           (case C is
              when '0' .. '9' => Character'Pos (C) - Character'Pos ('0'),
              when 'a' .. 'z' => Character'Pos (C) - Character'Pos ('a') + 10,
              when 'A' .. 'Z' => Character'Pos (C) - Character'Pos ('A') + 10,
              when others     => -1);
       begin
         (if N < Base then N else -1))
   with
     Post =>
       Value'Result < Base
       and then (if Base = 10 then (Value'Result >= 0) = Is_Digit (C))
       and then (if Base = 16 then (Value'Result >= 0) = Is_Hex (C));

   function Symbol (N : Digit_Code; Upper : Boolean := False) return Character
   is (if N < 10
       then Character'Val (Character'Pos ('0') + N)
       elsif Upper
       then Character'Val (Character'Pos ('A') + (N - 10))
       else Character'Val (Character'Pos ('a') + (N - 10)))
   with
     Post =>
       Value (Symbol'Result, 36) = N
       and then (for all Base in Radix =>
                   (if N < Base then Value (Symbol'Result, Base) = N))
       and then (if N < 16 then Is_Hex (Symbol'Result))
       and then (Symbol'Result = '0') = (N = 0);
end Ore.Characters;
