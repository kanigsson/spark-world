with Float_Text.Powers;
with Float_Text.Exact;

private package Float_Text.Exponents
  with SPARK_Mode, Always_Terminates
is
   subtype Binary_Exponent is Integer range -1074 .. 971;
   function Floor_Div (A : Integer; B : Positive) return Integer
   is (if A >= 0 then A / B else -1 - (-(A + 1)) / B);

   function Log2_Pow10 (P : Powers.Decimal_Power) return Integer
   is (Floor_Div (P * 108_853, 32_768))
   with Post => Log2_Pow10'Result in -1_200 .. 1_200;

   function Cox_Power
     (E : Binary_Exponent; Skew : Boolean) return Powers.Decimal_Power
   is (-(if Skew
         then Floor_Div (E * 631_305 - 261_663, 2**21)
         else Floor_Div (E * 78_913, 2**18)))
   with
     Post =>
       Cox_Power'Result in -292 .. 324
       and then E + Log2_Pow10 (Cox_Power'Result) + 3 in 3 .. 6;
   function Bias (P : Precision) return Integer
   is (if P = Binary32 then 127 else 1023);
   subtype Field_Index is Positive range 1 .. 3000;
   type Prefix_Grid is record
      Field : Field_Index;
      Shift : Natural range 8 .. 2047;
   end record;
   function Parser_Grid
     (P : Precision; Q : Powers.Decimal_Power; Z : Natural) return Prefix_Grid
   is (declare
         Frac : constant Integer := Exact.Fraction_Bits (P);
         L    : constant Integer := Log2_Pow10 (Q);
         E    : constant Integer :=
           Integer'Min (Bias (P) - 1 + Frac, Frac + 1 - (64 - Z) - L);
       begin
         (Frac + Bias (P) - E, Z - E - L - 3))
   with
     Pre  => Z in 4 .. 63,
     Post =>
       (declare
          Frac : constant Integer := Exact.Fraction_Bits (P);
          G    : constant Prefix_Grid := Parser_Grid'Result;
        begin
          G.Shift = Z - (Frac + Bias (P) - G.Field) - Log2_Pow10 (Q) - 3
          and then G.Shift >= 60 - Frac
          and then (if G.Field > 1 then G.Shift = 60 - Frac)),
     Inline;

   function YY_Shift (E : Binary_Exponent; K : Integer) return Integer
   is (E + Floor_Div ((-K) * 217_707, 2**16))
   with Pre => K in -324 .. 292;
   function YY_Exponent
     (E : Binary_Exponent; Irregular : Boolean) return Integer
   is (Floor_Div (E * 315_653 - Boolean'Pos (Irregular) * 131_072, 2**20))
   with
     Post =>
       YY_Exponent'Result in -324 .. 292
       and then YY_Shift (E, YY_Exponent'Result) in 0 .. 3;

end Float_Text.Exponents;
