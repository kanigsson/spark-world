with Float_Text.Scaling;
with Float_Text.Cache_Math;
with Float_Text.Powers;

private package Float_Text.Scale_Proof
  with SPARK_Mode, Ghost
is
   use type Cache_Math.Big.Big_Integer;

   procedure Exact_Scale
     (X : Bits; E : Powers.Decimal_Power; S : Scaling.Shift_Count)
   with
     Pre  => X mod 512 = 0 or else (X mod 16 = 0 and S >= 8),
     Post =>
       Cache_Math.Words.To_Big_Integer
         (Scaling.Full_Scale (X, Scaling.Cached (E), S))
       = Cache_Math.Code (X, E, S);
end Float_Text.Scale_Proof;
