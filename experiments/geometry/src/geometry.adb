package body Geometry
  with SPARK_Mode
is
   function Determinant (AX, AY, BX, BY : Displacement) return Minor
   is (AX * BY - AY * BX);

   function Squared_Distance (A, B : Point) return Distance
   is (DX (A, B) * DX (A, B) + DY (A, B) * DY (A, B));

   function Sign_Of (X : Exact_Determinant) return Sign
   is (if X.High < 0
       then Negative
       elsif X.High > 0 or else X.Low > 0
       then Positive_Sign
       else Zero);

   type Product is record
      High : Wide range -2**75 .. 2**75;
      Low  : Wide range -2**120 .. 2**120;
   end record;

   function Multiply (A : Distance; B : Minor) return Product
   with
     Post =>
       Value (Multiply'Result.High)
       * Value (Radix)
       + Value (Multiply'Result.Low)
       = Value (A) * Value (B)
   is
      AH : constant Wide := A / Radix;
      AL : constant Wide := A rem Radix;
      BH : constant Wide := B / Radix;
      BL : constant Wide := B rem Radix;
   begin
      pragma Assert (A = AH * Radix + AL and B = BH * Radix + BL);
      return (AH * BH * Radix + AH * BL + AL * BH, AL * BL);
   end Multiply;

   function Circle_Determinant (A, B, C, D : Point) return Exact_Determinant is
      P     : constant Product :=
        Multiply (Squared_Distance (A, D), Twice_Area (D, B, C));
      Q     : constant Product :=
        Multiply (Squared_Distance (B, D), Twice_Area (D, C, A));
      R     : constant Product :=
        Multiply (Squared_Distance (C, D), Twice_Area (D, A, B));
      L     : constant Wide := P.Low + Q.Low + R.Low;
      Digit : constant Wide := L mod Radix;
      Carry : constant Wide := (L - Digit) / Radix;
   begin
      pragma Assert (L = Carry * Radix + Digit);
      return (P.High + Q.High + R.High + Carry, Digit);
   end Circle_Determinant;
end Geometry;
