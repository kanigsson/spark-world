package Searches
  with SPARK_Mode, Pure, Always_Terminates
is
   function First (S : String; X : Character) return Natural
   with
     Post =>
       (if First'Result = 0
        then (for all K in S'Range => S (K) /= X)
        else
          First'Result in S'Range
          and then S (First'Result) = X
          and then (for all K in S'Range =>
                      (if K < First'Result then S (K) /= X)));

   function Last (S : String; X : Character) return Natural
   with
     Post =>
       (if Last'Result = 0
        then (for all K in S'Range => S (K) /= X)
        else
          Last'Result in S'Range
          and then S (Last'Result) = X
          and then (for all K in S'Range =>
                      (if K > Last'Result then S (K) /= X)));
end Searches;
