with Spark_Diffs; use Spark_Diffs;
with Text_Lines;  use Text_Lines;
with Line_Interning;
with Line_Distances;
with Line_Readable_Diffs;

package Text_Diffs
  with SPARK_Mode, Always_Terminates
is
   type Algorithm is (Histogram, Patience, Myers);

   function Byte_Path
     (Old, New_Text : String; A, B : Boundaries; S : Script) return Boolean
   is (Line_Interning.Indexed (Old, A)
       and then Frames (Old, A)
       and then Line_Interning.Indexed (New_Text, B)
       and then Frames (New_Text, B)
       and then S'First = 1
       and then S'Length <= A'Last + B'Last
       and then (if S'Length = 0
                 then A'Last = 0 and then B'Last = 0
                 else
                   S (1).Source = 0
                   and then S (1).Target = 0
                   and then Source_After (S (S'Last)) = A'Last
                   and then Target_After (S (S'Last)) = B'Last)
       and then (for all I in S'Range =>
                   S (I).Source <= A'Last
                   and then S (I).Target <= B'Last
                   and then (if S (I).Kind /= Insert
                             then S (I).Source < A'Last)
                   and then (if S (I).Kind /= Delete
                             then S (I).Target < B'Last)
                   and then (if S (I).Kind = Keep
                             then
                               Old
                                 (A (S (I).Source) + 1 .. A (S (I).Source + 1))
                               = New_Text
                                   (B (S (I).Target)
                                    + 1
                                    .. B (S (I).Target + 1)))
                   and then (if I < S'Last
                             then
                               Source_After (S (I)) = S (I + 1).Source
                               and then Target_After (S (I))
                                        = S (I + 1).Target)))
   with Ghost, Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   --  Caller-owned buffers keep allocation and input limits explicit.
   procedure Compare
     (Old, New_Text           : String;
      A, B                    : out Boundaries;
      Names, Old_IDs, New_IDs : out Sequence;
      S                       : out Script;
      Last                    : out Natural;
      Method                  : Algorithm := Histogram)
   with
     Pre  =>
       Old'First = 1
       and then New_Text'First = 1
       and then Old'Length <= Line_Interning.Max_Bytes
       and then New_Text'Length <= Line_Interning.Max_Bytes
       and then A'First = 0
       and then A'Last = Line_Count (Old)
       and then B'First = 0
       and then B'Last = Line_Count (New_Text)
       and then Names'First = 1
       and then Names'Last = A'Last + B'Last
       and then Old_IDs'First = 1
       and then Old_IDs'Last = A'Last
       and then New_IDs'First = 1
       and then New_IDs'Last = B'Last
       and then S'First = 1
       and then S'Last = Names'Last,
     Post =>
       Last <= S'Length
       and then Line_Interning.Indexed (Old, A)
       and then Frames (Old, A)
       and then Line_Interning.Indexed (New_Text, B)
       and then Frames (New_Text, B)
       and then Line_Interning.Equivalent (Old, New_Text, A, B, Names)
       and then (for all I in Old_IDs'Range => Old_IDs (I) = Names (I))
       and then (for all I in New_IDs'Range =>
                   New_IDs (I) = Names (A'Last + I))
       and then Describes (Old_IDs, New_IDs, S (1 .. Last))
       and then (if Method = Myers
                 then
                   Edit_Cost (S (1 .. Last))
                   = Line_Distances.Optimum
                       (Old_IDs,
                        New_IDs,
                        A'Last,
                        B'Last,
                        Line_Distances.Insert_Delete)
                 else
                   Retains
                     (S (1 .. Last),
                      Line_Readable_Diffs.Readable.Chosen_Matches
                        (Old_IDs,
                         New_IDs,
                         (if Method = Patience
                          then Line_Readable_Diffs.Anchors.Patience
                          else Line_Readable_Diffs.Anchors.Histogram))))
       and then Byte_Path (Old, New_Text, A, B, S (1 .. Last));
end Text_Diffs;
