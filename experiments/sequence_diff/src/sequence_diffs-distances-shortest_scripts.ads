with Sequence_Diffs.Distances.Subsequences;

generic
   with package Witnesses is new Sequence_Diffs.Distances.Subsequences (<>);
package Sequence_Diffs.Distances.Shortest_Scripts with SPARK_Mode, Pure is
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
