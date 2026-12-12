private package SAT.Reasons
  with SPARK_Mode, Always_Terminates
is
   Limit : constant := 12;
   type Clause is record
      Size : Natural range 0 .. Limit := 0;
      Data : Literal_Array (1 .. Limit) := [others => 1];
   end record;

   function Contains (C : Clause; L : Literal) return Boolean
   is (for some I in 1 .. C.Size => C.Data (I) = L)
   with Ghost;

   function Mentions (C : Clause; V : Variable) return Boolean
   is (for some I in 1 .. C.Size => abs C.Data (I) = V);

   --  Form the union without either polarity of Pivot. The caller checks
   --  the polarities needed for sound resolution. On overflow R contains
   --  Limit distinct literals and at least one more was needed.
   procedure Resolve
     (A, B : Clause; Pivot : Variable; R : out Clause; OK : out Boolean)
   with
     Post =>
       (for all I in 1 .. R.Size =>
          abs R.Data (I) /= Pivot
          and (Contains (A, R.Data (I)) or Contains (B, R.Data (I))))
       and (for all I in 1 .. R.Size =>
              (for all J in 1 .. I - 1 => R.Data (J) /= R.Data (I)))
       and (if OK
            then
              (for all I in 1 .. A.Size =>
                 (if abs A.Data (I) /= Pivot then Contains (R, A.Data (I))))
              and (for all I in 1 .. B.Size =>
                     (if abs B.Data (I) /= Pivot
                      then Contains (R, B.Data (I))))
            else
              R.Size = Limit
              and ((for some I in 1 .. A.Size =>
                      abs A.Data (I) /= Pivot and not Contains (R, A.Data (I)))
                   or (for some I in 1 .. B.Size =>
                         abs B.Data (I) /= Pivot
                         and not Contains (R, B.Data (I)))));
end SAT.Reasons;
