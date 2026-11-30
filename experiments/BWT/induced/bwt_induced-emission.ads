with BWT.Bijective;
with BWT_Induced.Factors;

private package BWT_Induced.Emission
  with SPARK_Mode
is
   function Ordered (S : String; SA : Numbers) return Boolean
   is (Permutation (SA)
       and then SA'Length = S'Length
       and then (for all I in SA'Range =>
                   (for all J in I .. SA'Last =>
                      BWT.Key_LE
                        (S,
                         BWT.Bijective.Factor_Rotations (S) (SA (I)),
                         BWT.Bijective.Factor_Rotations (S) (SA (J)),
                         BWT.Later_First))))
   with Ghost, Pre => BWT.Supported (S);

   --  This boundary is useful independently of the sorting algorithm: given
   --  the canonical factors and their sorted positions, emission meets the
   --  public transform specification.
   function Finish (S : String; Ends, SA : Numbers) return String
   with
     Inline,
     Pre  =>
       BWT.Supported (S)
       and then Factors.Matches (Ends, BWT.Bijective.Factor_Rotations (S))
       and then Ordered (S, SA),
     Post =>
       BWT.Supported (Finish'Result)
       and then Finish'Result'Length = S'Length
       and then BWT.Is_Bijective_BWT (S, Finish'Result);
end BWT_Induced.Emission;
