with Line_Alignments; use Line_Alignments;
with Merge_Paths;     use Merge_Paths;
with Spark_Diffs;     use Spark_Diffs;
with Text_Lines;      use Text_Lines;
with Text_Merges;     use Text_Merges;

package Merge_Witnesses
  with SPARK_Mode, Always_Terminates
is
   --  Distance is supplied by the pairwise search. Check the cost
   --  independently of the trace, including every retained line.
   function Valid
     (Base, Side : String; B, S : Boundaries; P : Matches; Distance : Natural)
      return Boolean
   is (Ordered (P, B'Last, S'Last)
       and then B'Last + S'Last - 2 * P'Length = Distance
       and then (for all K of P => Same_Line (Base, B, K.X, Side, S, K.Y)))
   with Pre => Indexed (Base, B) and then Indexed (Side, S);

   type Checked (Length : Natural) is record
      Accepted : Boolean;
      Output   : Merge_Result (Length);
   end record;

   function Replay
     (Base, Left, Right : String;
      B, L, R           : Boundaries;
      LM, RM            : Matches;
      LD, RD            : Natural) return Checked
   with
     Pre  =>
       Indexed (Base, B)
       and then Indexed (Left, L)
       and then Indexed (Right, R),
     Post =>
       Replay'Result.Accepted
       = (Valid (Base, Left, B, L, LM, LD)
          and then Valid (Base, Right, B, R, RM, RD))
       and then (if Replay'Result.Accepted
                 then
                   Matches_Plan
                     (Base,
                      Left,
                      Right,
                      Join
                        (B,
                         L,
                         R,
                         Gaps (LM, B'Last, L'Last),
                         Gaps (RM, B'Last, R'Last)),
                      Replay'Result.Output));
end Merge_Witnesses;
