package body SAT.Reasons
  with SPARK_Mode
is
   procedure Resolve
     (A, B : Clause; Pivot : Variable; R : out Clause; OK : out Boolean) is
   begin
      R := (others => <>);
      for I in 1 .. A.Size + B.Size loop
         declare
            L : constant Literal :=
              (if I <= A.Size then A.Data (I) else B.Data (I - A.Size));
         begin
            if abs L /= Pivot
              and then (for all K in 1 .. R.Size => R.Data (K) /= L)
            then
               if R.Size = Limit then
                  OK := False;
                  return;
               end if;
               R.Size := R.Size + 1;
               R.Data (R.Size) := L;
            end if;
         end;

         pragma
           Loop_Invariant
             (for all J in 1 .. R.Size =>
                abs R.Data (J) /= Pivot
                and (Contains (A, R.Data (J)) or Contains (B, R.Data (J))));
         pragma
           Loop_Invariant
             (for all J in 1 .. R.Size =>
                (for all K in 1 .. J - 1 => R.Data (K) /= R.Data (J)));
         pragma
           Loop_Invariant
             (for all J in 1 .. Integer'Min (I, A.Size) =>
                (if abs A.Data (J) /= Pivot then Contains (R, A.Data (J))));
         pragma
           Loop_Invariant
             (for all J in 1 .. I - A.Size =>
                (if abs B.Data (J) /= Pivot then Contains (R, B.Data (J))));
      end loop;
      OK := True;
   end Resolve;
end SAT.Reasons;
