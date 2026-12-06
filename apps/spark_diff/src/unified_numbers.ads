

--  Decimal values are defined by the value of their prefix and last digit.
--  -1 denotes overflow or a non-digit. The empty prefix has value zero.

package Unified_Numbers
  with SPARK_Mode, Pure, Always_Terminates
is
   Max_Input : constant := Integer'Last / 8;
   subtype Offset is Natural range 0 .. Max_Input;
   subtype Decoded is Integer range -1 .. Max_Input;
   function Append_Digit (Value : Decoded; C : Character) return Decoded
   is (if Value < 0 or else C not in '0' .. '9'
       then -1
       else
         (declare
            D : constant Natural := Character'Pos (C) - Character'Pos ('0');
          begin
            (if Value > (Max_Input - D) / 10 then -1 else 10 * Value + D)));

   function Value (Text : String) return Decoded
   is (if Text'Length = 0
       then 0
       else
         Append_Digit
           (Value (Text (Text'First .. Text'Last - 1)), Text (Text'Last)))
   with Ghost, Subprogram_Variant => (Decreases => Text'Length);

   function Decimal (N : Offset) return String
   with
     Post =>
       Decimal'Result'First = 1
       and then Decimal'Result'Length in 1 .. Natural'Width - 1
       and then Value (Decimal'Result) = N
       and then (for all C of Decimal'Result => C in '0' .. '9');
end Unified_Numbers;
