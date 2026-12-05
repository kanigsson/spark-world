package body Float_Text.Tenth
  with SPARK_Mode
is
   use Interfaces;
   use type Scaling.Wide;

   procedure Word_Theorem
     (X : Bits; S : Scaling.Shift_Count; K, Q, R : Scaling.Wide; Code : Bits)
   with
     Pre  =>
       K
       = Scaling.Wide (X)
         * 16#CCCC_CCCC_CCCC_CCCD#
         - Shift_Right (Scaling.Wide (X) * 16#3333_3333_3333_3333#, 64)
       and then Q = Shift_Right (K, 65 + S)
       and then R = K - Shift_Left (Q, 65 + S)
       and then Code = 2 * Bits (Q) + Boolean'Pos (R > 1),
     Post =>
       (declare
          A : constant Big_Integer := 2 * Exact.Words.To_Big_Integer (X);
          D : constant Big_Integer := 5 * Big_Integer'(2)**S;
        begin
          Exact.Words.To_Big_Integer (Code) = A / D + (A + D - 1) / D)
   is
   begin
      null;
   end Word_Theorem;

   procedure Check_Row (X : Bits; S : Scaling.Shift_Count) is
      C    : constant Scaling.Power := Scaling.Cached (-1);
      K    : constant Scaling.Wide := Scaling.Corrected (X, C);
      Q    : constant Scaling.Wide := Shift_Right (K, 65 + S);
      Mask : constant Scaling.Wide :=
        Shift_Left (Scaling.Wide'(1), 65 + S) - 1;
      R    : constant Scaling.Wide := K and Mask;
      Code : constant Bits := Scaling.Scale_Aligned (X, C, S);
   begin
      Scaling.Expand_Full_Scale (X, C, S);
      pragma
        Assert
          (C.High = 16#CCCC_CCCC_CCCC_CCCD#
             and C.Correction = 16#3333_3333_3333_3333#);
      pragma
        Assert
          (K
             = Scaling.Wide (X)
               * 16#CCCC_CCCC_CCCC_CCCD#
               - Shift_Right (Scaling.Wide (X) * 16#3333_3333_3333_3333#, 64));
      pragma Assert (Shift_Left (Q, 65 + S) = (K and not Mask));
      pragma Assert (R + (K and not Mask) = K);
      pragma Assert (Code = 2 * Bits (Q) + Boolean'Pos (R > 1));
      Word_Theorem (X, S, K, Q, R, Code);
   end Check_Row;
end Float_Text.Tenth;
