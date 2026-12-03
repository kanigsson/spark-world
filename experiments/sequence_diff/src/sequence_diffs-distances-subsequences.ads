generic
package Sequence_Diffs.Distances.Subsequences with SPARK_Mode, Pure is
   procedure Hirschberg
     (A, B : Sequence; List : out Matches; Last : out Natural)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then List'First = 1
       and then List'Last = Natural'Min (A'Length, B'Length),
     Post   =>
       Last <= List'Length
       and then Common (A, B, List (1 .. Last), 0, 0, A'Length, B'Length)
       and then 2 * Last + Optimum (A, B, A'Length, B'Length, Insert_Delete)
                = A'Length + B'Length;

   procedure Lemma_Length_Bound
     (A, B : Sequence; List : Matches; X, Y, I, J : Count)
   with
     Ghost,
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then Common (A, B, List, X, Y, I, J)
       and then List'Length <= Max_Length,
     Post   =>
       2 * List'Length
       <= (I - X) + (J - Y) - Cost_Between (A, B, X, Y, I, J, Insert_Delete);
end Sequence_Diffs.Distances.Subsequences;
