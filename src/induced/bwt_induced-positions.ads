with BWT.Ranks;

private package BWT_Induced.Positions
  with SPARK_Mode, Ghost
is
   function Mapping_Of (SA : Numbers) return BWT.Ranks.Mapping
   with
     Ghost,
     Pre  => Permutation (SA),
     Post =>
       Mapping_Of'Result'First = 1
       and then Mapping_Of'Result'Length = SA'Length
       and then BWT.Ranks.Permutation (Mapping_Of'Result)
       and then (for all I in SA'Range => Mapping_Of'Result (I) = SA (I));

   function Inverse (SA : Numbers) return Numbers
   with
     Pre  => Permutation (SA),
     Post =>
       Inverse'Result'Length = SA'Length
       and then Permutation (Inverse'Result)
       and then (for all I in SA'Range => Inverse'Result (SA (I)) = I)
       and then (for all P in SA'Range => SA (Inverse'Result (P)) = P);

   function Locations (SA : Numbers) return Numbers
   with
     Pre  => Partial_Permutation (SA),
     Post =>
       Locations'Result'First = 1
       and then Locations'Result'Length = SA'Length
       and then (for all P in SA'Range =>
                   Locations'Result (P) in 0 .. SA'Length
                   and then (if Locations'Result (P) > 0
                             then SA (Locations'Result (P)) = P))
       and then (for all I in SA'Range =>
                   (if SA (I) > 0 then Locations'Result (SA (I)) = I));

   procedure Total_Coverage (SA, Loc : Numbers)
   with
     Pre  =>
       SA'First = 1
       and then SA'Length <= BWT.Max_Length
       and then Loc'First = 1
       and then Loc'Length = SA'Length
       and then (for all P in Loc'Range =>
                   Loc (P) in SA'Range and then SA (Loc (P)) = P),
     Post =>
       Permutation (SA) and then (for all I in SA'Range => Loc (SA (I)) = I);

   --  A prefix of distinct marked positions, each followed by an unmarked
   --  position, contains at most half the input positions.
   procedure Half_Bound (SA, Marks : Numbers; M : Natural)
   with
     Pre  =>
       SA'First = 1
       and then Marks'First = 1
       and then SA'Length = Marks'Length
       and then SA'Length <= BWT.Max_Length
       and then M <= SA'Length
       and then (for all I in 1 .. M =>
                   SA (I) in Marks'Range and then Marks (SA (I)) > 0)
       and then (for all I in 1 .. M =>
                   (for all J in 1 .. M => (if I /= J then SA (I) /= SA (J))))
       and then (for all P in Marks'Range =>
                   (if Marks (P) > 0
                    then P < Marks'Last and then Marks (P + 1) = 0)),
     Post => M <= SA'Length / 2;
end BWT_Induced.Positions;
