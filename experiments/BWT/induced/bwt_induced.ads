with BWT;

--  Experimental circular induced sorter. The functional postcondition below
--  is a proof obligation, not yet a completed theorem. The public BWT API
--  does not use this prototype.

package BWT_Induced
  with SPARK_Mode
is
   function Encode (S : String) return String
   with
     Pre  => BWT.Supported (S),
     Post =>
       Encode'Result'First = 1
       and then Encode'Result'Length = S'Length
       and then BWT.Is_Bijective_BWT (S, Encode'Result);
private
   type Numbers is array (Positive range <>) of Natural;

   --  Zero denotes an empty slot; occupied slots name distinct positions.
   function Partial_Permutation (SA : Numbers) return Boolean
   is (SA'First = 1
       and then SA'Length <= BWT.Max_Length
       and then (for all P of SA => P in 0 .. SA'Length)
       and then (for all I in SA'Range =>
                   (for all J in SA'Range =>
                      (if I /= J and then SA (I) > 0 then SA (I) /= SA (J)))))
   with Ghost;

   function Permutation (SA : Numbers) return Boolean
   is (SA'First = 1
       and then SA'Length <= BWT.Max_Length
       and then (for all P of SA => P in SA'Range)
       and then (for all I in SA'Range =>
                   (for all J in SA'Range =>
                      (if I /= J then SA (I) /= SA (J)))))
   with Ghost;
end BWT_Induced;
