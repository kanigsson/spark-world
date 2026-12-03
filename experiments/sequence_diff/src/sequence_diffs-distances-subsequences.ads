generic
package Sequence_Diffs.Distances.Subsequences with SPARK_Mode, Pure is
   type Matched_Pair is record
      X, Y : Positive;  -- one-based offsets, including for input slices
   end record;
   type Matches is array (Positive range <>) of Matched_Pair;

   function Common
     (A, B : Sequence; List : Matches; X, Y, I, J : Count) return Boolean
   is (I in X .. A'Length
       and then J in Y .. B'Length
       and then (for all K in List'Range =>
                   List (K).X in X + 1 .. I
                   and then List (K).Y in Y + 1 .. J
                   and then A (A'First + (List (K).X - 1))
                            = B (B'First + (List (K).Y - 1))
                   and then (if K > List'First
                             then
                               List (K - 1).X < List (K).X
                               and then List (K - 1).Y < List (K).Y)));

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
