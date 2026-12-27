package body Merge_Prefixes
  with SPARK_Mode
is
   function Common
     (Candidate : String; Offset : Natural; Part : String) return Natural
   is
      N : Natural := 0;
   begin
      while N < Candidate'Length - Offset
        and then N < Part'Length
        and then Candidate (Candidate'First + (Offset + N))
                 = Part (Part'First + N)
      loop
         N := N + 1;
         pragma
           Loop_Invariant
             (N <= Candidate'Length - Offset and N <= Part'Length);
         pragma
           Loop_Invariant
             (for all I in 1 .. N =>
                Candidate (Candidate'First + (Offset + I - 1))
                = Part (Part'First + (I - 1)));
         pragma Loop_Variant (Increases => N);
      end loop;
      return N;
   end Common;
end Merge_Prefixes;
