with Float_Text.Scaling;
with Float_Text.Exact;

private package Float_Text.Tenth
  with SPARK_Mode, Ghost
is
   use Exact.Big;
   procedure Check_Row (X : Bits; S : Scaling.Shift_Count)
   with
     Pre  => X mod 512 = 0 or else (X mod 16 = 0 and S >= 8),
     Post =>
       (declare
          A : constant Big_Integer := 2 * Exact.Words.To_Big_Integer (X);
          D : constant Big_Integer := 5 * Big_Integer'(2)**S;
        begin
          Exact.Words.To_Big_Integer
            (Scaling.Scale_Aligned (X, Scaling.Cached (-1), S))
          = A / D + (A + D - 1) / D);
end Float_Text.Tenth;
