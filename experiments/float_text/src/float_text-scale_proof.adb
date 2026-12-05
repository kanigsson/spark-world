package body Float_Text.Scale_Proof
  with SPARK_Mode
is
   use Interfaces;
   use type Scaling.Wide;
   procedure Word_Theorem
     (X             : Bits;
      E             : Powers.Decimal_Power;
      S             : Scaling.Shift_Count;
      H, Delta_Limb : Bits;
      K, Q, R       : Scaling.Wide;
      Code          : Bits)
   with
     Pre  =>
       (X mod 512 = 0 or else (X mod 16 = 0 and S >= 8))
       and then Cache_Math.Words.To_Big_Integer (H)
                * 2**64
                - Cache_Math.Words.To_Big_Integer (Delta_Limb)
                = Cache_Math.Rounded (E)
       and then K
                = Scaling.Wide (X)
                  * Scaling.Wide (H)
                  - Shift_Right
                      (Scaling.Wide (X) * Scaling.Wide (Delta_Limb), 64)
       and then Q = Shift_Right (K, 65 + S)
       and then R = K - Shift_Left (Q, 65 + S)
       and then Code = 2 * Bits (Q) + Boolean'Pos (R > 1),
     Post => Cache_Math.Words.To_Big_Integer (Code) = Cache_Math.Code (X, E, S)
   is
   begin
      null;
   end Word_Theorem;

   procedure Exact_Scale
     (X : Bits; E : Powers.Decimal_Power; S : Scaling.Shift_Count)
   is
      C    : constant Scaling.Power := Scaling.Cached (E);
      K    : constant Scaling.Wide := Scaling.Corrected (X, C);
      Q    : constant Scaling.Wide := Shift_Right (K, 65 + S);
      Mask : constant Scaling.Wide :=
        Shift_Left (Scaling.Wide'(1), 65 + S) - 1;
      R    : constant Scaling.Wide := K and Mask;
      Code : constant Bits := Scaling.Full_Scale (X, C, S);
   begin
      Scaling.Check_Cache (E);
      Scaling.Expand_Full_Scale (X, C, S);
      pragma Assert (Shift_Left (Q, 65 + S) = (K and not Mask));
      pragma Assert (R + (K and not Mask) = K);
      Word_Theorem (X, E, S, C.High, C.Correction, K, Q, R, Code);
   end Exact_Scale;
end Float_Text.Scale_Proof;
