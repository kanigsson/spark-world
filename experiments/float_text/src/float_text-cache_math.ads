with Ada.Numerics.Big_Numbers.Big_Integers;

private package Float_Text.Cache_Math
  with SPARK_Mode, Ghost
is
   package Big renames Ada.Numerics.Big_Numbers.Big_Integers;
   use Big;
   package Words is new Unsigned_Conversions (Bits);
   package Wide_Words is new Unsigned_Conversions (Interfaces.Unsigned_128);

   subtype Decimal_Index is Integer range -341 .. 325;
   function Binary_Log (Q : Decimal_Index) return Integer
   is (if Q >= 0
       then Q * 108_853 / 32_768
       else -1 - (-(Q * 108_853 + 1)) / 32_768);
   function Binary_Factor (Q : Decimal_Index) return Integer
   is (Q + 127 - Binary_Log (Q));
   function Numerator (Q : Decimal_Index) return Valid_Big_Integer
   is (Big_Integer'(5)
       **Integer'Max (Q, 0)
       * Big_Integer'(2)**Integer'Max (Binary_Factor (Q), 0));
   function Denominator (Q : Decimal_Index) return Valid_Big_Integer
   is (Big_Integer'(5)
       **Integer'Max (-Q, 0)
       * Big_Integer'(2)**Integer'Max (-Binary_Factor (Q), 0))
   with Post => Denominator'Result > 0;
   function Rounded (Q : Decimal_Index) return Valid_Big_Integer
   is ((Numerator (Q) + Denominator (Q) - 1) / Denominator (Q));
   function Code
     (X : Bits; Q : Decimal_Index; S : Natural) return Valid_Big_Integer
   is (declare
         A : constant Big_Integer := Words.To_Big_Integer (X) * Numerator (Q);
         D : constant Big_Integer :=
           Big_Integer'(2)**(129 + S) * Denominator (Q);
       begin
         A / D + (A + D - 1) / D)
   with Pre => S <= 63;
end Float_Text.Cache_Math;
