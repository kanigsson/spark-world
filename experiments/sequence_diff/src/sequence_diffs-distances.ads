generic
package Sequence_Diffs.Distances with SPARK_Mode, Pure is
   type Edit_Metric is (Insert_Delete, Levenshtein);

   function In_Range (A, B : Sequence) return Boolean
   is (A'Length <= Max_Length and then B'Length <= Max_Length);

   function Diagonal_Cost
     (Left, Right : Symbol; Metric : Edit_Metric) return Natural
   is (if Left = Right then 0 elsif Metric = Levenshtein then 1 else 2);

   --  A grid path ends with a deletion, insertion or aligned pair. Under
   --  Insert_Delete a mismatching aligned pair abbreviates two edits.
   function Optimum
     (A, B : Sequence; I, J : Count; Metric : Edit_Metric) return Natural
   is (if I = 0
       then J
       elsif J = 0
       then I
       else
         Natural'Min
           (1
            + Natural'Min
                (Optimum (A, B, I - 1, J, Metric),
                 Optimum (A, B, I, J - 1, Metric)),
            Diagonal_Cost
              (A (A'First + (I - 1)), B (B'First + (J - 1)), Metric)
            + Optimum (A, B, I - 1, J - 1, Metric)))
   with
     Ghost,
     Pre                =>
       In_Range (A, B) and then I <= A'Length and then J <= B'Length,
     Post               => Optimum'Result in abs (I - J) .. I + J,
     Subprogram_Variant => (Decreases => I + J);

   function Reference (A, B : Sequence; Metric : Edit_Metric) return Natural
   with
     Global => null,
     Pre    => In_Range (A, B),
     Post   => Reference'Result = Optimum (A, B, A'Length, B'Length, Metric);

   --  Return the exact Levenshtein distance through Limit, or Limit + 1.
   function Ukkonen (A, B : Sequence; Limit : Count) return Natural
   with
     Global => null,
     Pre    => In_Range (A, B),
     Post   =>
       Ukkonen'Result
       = Natural'Min
           (Limit + 1, Optimum (A, B, A'Length, B'Length, Levenshtein));
end Sequence_Diffs.Distances;
