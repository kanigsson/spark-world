with Sequence_Diffs.Distances.Subsequences;

generic
   with package Witnesses is new Sequence_Diffs.Distances.Subsequences (<>);
package Sequence_Diffs.Distances.Shortest_Scripts with SPARK_Mode, Pure is
   --  Stop at Budget edits. Every optimum uses the same numbers of
   --  deletions and insertions, regardless of which matches it keeps.
   procedure Probe
     (A, B                  : Sequence;
      Budget                : Natural;
      Found                 : out Boolean;
      Deletions, Insertions : out Count)
   with
     Global => null,
     Always_Terminates,
     Pre    => In_Range (A, B),
     Post   =>
       (if Found
        then
          Deletions <= A'Length
          and then Insertions <= B'Length
          and then A'Length - Deletions = B'Length - Insertions
          and then Deletions + Insertions <= Budget
          and then Deletions + Insertions
                   = Optimum (A, B, A'Length, B'Length, Insert_Delete)
        else Budget < Optimum (A, B, A'Length, B'Length, Insert_Delete));

   --  Search the first Trace_Depth edit layers with Myers. Hirschberg
   --  reconstructs the optimum in linear space beyond that depth.
   procedure Optimal_Matches
     (A, B        : Sequence;
      Trace_Depth : Natural;
      Pairs       : out Matches;
      Last        : out Natural)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then Pairs'First = 1
       and then Pairs'Last = Natural'Min (A'Length, B'Length),
     Post   =>
       Last <= Pairs'Length
       and then Common (A, B, Pairs (1 .. Last), 0, 0, A'Length, B'Length)
       and then 2 * Last + Optimum (A, B, A'Length, B'Length, Insert_Delete)
                = A'Length + B'Length;

   --  Compare the grid minimum with any replayable edit script, including
   --  a script constructed by an entirely different algorithm.
   procedure Lemma_Script_Bound (A, B : Sequence; Alternative : Script)
   with
     Ghost,
     Global => null,
     Always_Terminates,
     Pre    => In_Range (A, B) and then Describes (A, B, Alternative),
     Post   =>
       Optimum (A, B, A'Length, B'Length, Insert_Delete)
       <= Edit_Cost (Alternative);

   --  Cap the Myers search depth, then use linear-space Hirschberg.
   --  The depth changes traceback storage and tie placement only.
   procedure Optimal_Script
     (A, B        : Sequence;
      Trace_Depth : Natural;
      S           : out Script;
      Last        : out Natural)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then A'First = 1
       and then B'First = 1
       and then S'First = 1
       and then S'Length = A'Length + B'Length,
     Post   =>
       Last <= S'Length
       and then Describes (A, B, S (1 .. Last))
       and then Apply (S (1 .. Last), A) = B
       and then Edit_Cost (S (1 .. Last))
                = Optimum (A, B, A'Length, B'Length, Insert_Delete);

   procedure Myers (A, B : Sequence; S : out Script; Last : out Natural)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then A'First = 1
       and then B'First = 1
       and then S'First = 1
       and then S'Length = A'Length + B'Length,
     Post   =>
       Last <= S'Length
       and then Describes (A, B, S (1 .. Last))
       and then Apply (S (1 .. Last), A) = B
       and then Edit_Cost (S (1 .. Last))
                = Optimum (A, B, A'Length, B'Length, Insert_Delete);
end Sequence_Diffs.Distances.Shortest_Scripts;
