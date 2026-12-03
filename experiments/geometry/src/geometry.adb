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

   function Full_Sum
     (A, B, C : Distance; L, M, N : Minor) return Exact_Determinant
   with
     Post =>
       Value (Full_Sum'Result)
       = Value (A) * Value (L) + Value (B) * Value (M) + Value (C) * Value (N)
   is
      P     : constant Product := Multiply (A, L);
      Q     : constant Product := Multiply (B, M);
      R     : constant Product := Multiply (C, N);
      Low   : constant Wide := P.Low + Q.Low + R.Low;
      Digit : constant Wide := Low mod Radix;
      Carry : constant Wide := (Low - Digit) / Radix;
   begin
      pragma Assert (Low = Carry * Radix + Digit);
      return (P.High + Q.High + R.High + Carry, Digit);
   end Full_Sum;

   function Circle_Determinant (A, B, C, D : Point) return Exact_Determinant
   is (Full_Sum
         (Squared_Distance (A, D),
          Squared_Distance (B, D),
          Squared_Distance (C, D),
          Twice_Area (D, B, C),
          Twice_Area (D, C, A),
          Twice_Area (D, A, B)));

   subtype Factor is Wide range -2**61 .. 2**61;
   function Small_Sum (A, B, C, L, M, N : Factor) return Sign
   is (Sign_Of (A * L + B * M + C * N))
   with
     Post =>
       Small_Sum'Result
       = Model_Sign
           (Value (A)
            * Value (L)
            + Value (B) * Value (M)
            + Value (C) * Value (N));

   function In_Circle (A, B, C, D : Point) return Sign is
      PA : constant Distance := Squared_Distance (A, D);
      PB : constant Distance := Squared_Distance (B, D);
      PC : constant Distance := Squared_Distance (C, D);
      MA : constant Minor := Twice_Area (D, B, C);
      MB : constant Minor := Twice_Area (D, C, A);
      MC : constant Minor := Twice_Area (D, A, B);
   begin
      if PA in Factor
        and then PB in Factor
        and then PC in Factor
        and then MA in Factor
        and then MB in Factor
        and then MC in Factor
      then
         return Small_Sum (PA, PB, PC, MA, MB, MC);
      end if;
      return Sign_Of (Full_Sum (PA, PB, PC, MA, MB, MC));
   end In_Circle;
end Geometry;
