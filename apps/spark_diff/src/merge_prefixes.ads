--  Candidate output and fragments may have unrelated bounds. Offsets are
--  consumed byte counts, including any inserted conflict marker bytes.

package Merge_Prefixes
  with SPARK_Mode, Pure, Always_Terminates
is
   function Common
     (Candidate : String; Offset : Natural; Part : String) return Natural
   with
     Pre  => Offset <= Candidate'Length,
     Post =>
       Common'Result <= Candidate'Length - Offset
       and then Common'Result <= Part'Length
       and then (for all I in 1 .. Common'Result =>
                   Candidate (Candidate'First + (Offset + I - 1))
                   = Part (Part'First + (I - 1)))
       and then (Common'Result = Candidate'Length - Offset
                 or else Common'Result = Part'Length
                 or else Candidate (Candidate'First + (Offset + Common'Result))
                         /= Part (Part'First + Common'Result));
end Merge_Prefixes;
