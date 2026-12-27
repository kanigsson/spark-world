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
   function Cost_Between
     (A, B : Sequence; X, Y, I, J : Count; Metric : Edit_Metric) return Natural
   is (if I = X
       then J - Y
       elsif J = Y
       then I - X
       else
         Natural'Min
           (1
            + Natural'Min
                (Cost_Between (A, B, X, Y, I - 1, J, Metric),
                 Cost_Between (A, B, X, Y, I, J - 1, Metric)),
            Diagonal_Cost
              (A (A'First + (I - 1)), B (B'First + (J - 1)), Metric)
            + Cost_Between (A, B, X, Y, I - 1, J - 1, Metric)))
   with
     Ghost,
     Pre                =>
       In_Range (A, B) and then I in X .. A'Length and then J in Y .. B'Length,
     Post               =>
       Cost_Between'Result in abs ((I - X) - (J - Y)) .. (I - X) + (J - Y),
     Subprogram_Variant => (Decreases => I + J);

   function Optimum
     (A, B : Sequence; I, J : Count; Metric : Edit_Metric) return Natural
   is (Cost_Between (A, B, 0, 0, I, J, Metric))
   with
     Ghost,
     Pre  => In_Range (A, B) and then I <= A'Length and then J <= B'Length,
     Post => Optimum'Result in abs (I - J) .. I + J;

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
private
   type Costs is array (Natural range <>) of Natural;
   --  Moving one column adds or removes at most one insertion.
   function Smooth (Row : Costs) return Boolean
   is (for all J in Row'First + 1 .. Row'Last =>
         abs (Row (J) - Row (J - 1)) <= 1)
   with Ghost, Pre => Row'First = 0;

   procedure Advance
     (A, B : Sequence; I : Positive; Metric : Edit_Metric; Row : in out Costs)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       (Static =>
          In_Range (A, B)
          and then I <= A'Length
          and then Row'First = 0
          and then Row'Last = B'Length
          and then Smooth (Row)
          and then (for all J in Row'Range =>
                      Row (J) = Optimum (A, B, I - 1, J, Metric))),
     Post   =>
       Smooth (Row)
       and then (for all J in Row'Range =>
                   Row (J) = Optimum (A, B, I, J, Metric));

   procedure Prefix_Row
     (A, B : Sequence; N : Count; Metric : Edit_Metric; Row : out Costs)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then N <= A'Length
       and then Row'First = 0
       and then Row'Last = B'Length,
     Post   =>
       Smooth (Row)
       and then (for all J in Row'Range =>
                   Row (J) = Optimum (A, B, N, J, Metric));
end Sequence_Diffs.Distances;
