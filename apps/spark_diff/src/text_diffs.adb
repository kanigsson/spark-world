with Line_Shortest_Scripts;

package body Text_Diffs
  with SPARK_Mode
is
   procedure Equal_Through (Key, A, B : String)
   with Ghost, Pre => Key = A and then Key = B, Post => A = B
   is
   begin
      for Offset in 0 .. A'Length - 1 loop
         pragma Assert (A (A'First + Offset) = Key (Key'First + Offset));
         pragma Assert (B (B'First + Offset) = Key (Key'First + Offset));
         pragma
           Loop_Invariant
             (for all J in 0 .. Offset => A (A'First + J) = B (B'First + J));
      end loop;
   end Equal_Through;

   procedure Equal_Keys
     (Old, New_Text : String; A, B : Boundaries; I, J : Positive)
   with
     Ghost,
     Pre  =>
       Line_Interning.Indexed (Old, A)
       and then Line_Interning.Indexed (New_Text, B)
       and then I <= A'Last
       and then J <= B'Last
       and then Line_Interning.Key (Old, New_Text, A, B, I)
                = Line_Interning.Key (Old, New_Text, A, B, A'Last + J),
     Post => Old (A (I - 1) + 1 .. A (I)) = New_Text (B (J - 1) + 1 .. B (J))
   is
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Line_Interning.Key);
      L : constant String := Line_Interning.Key (Old, New_Text, A, B, I);
      R : constant String :=
        Line_Interning.Key (Old, New_Text, A, B, A'Last + J);
   begin
      Equal_Through (R, L, New_Text (B (J - 1) + 1 .. B (J)));
      Equal_Through
        (L, Old (A (I - 1) + 1 .. A (I)), New_Text (B (J - 1) + 1 .. B (J)));
   end Equal_Keys;

   procedure Split_Input (Text : String; Ends : out Boundaries)
   with
     Pre  =>
       Text'First = 1
       and then Text'Length <= Line_Interning.Max_Bytes
       and then Ends'First = 0
       and then Ends'Last = Line_Count (Text),
     Post => Frames (Text, Ends) and then Line_Interning.Indexed (Text, Ends)
   is
   begin
      Split (Text, Ends);
   end Split_Input;

   procedure Compare
     (Old, New_Text           : String;
      A, B                    : out Boundaries;
      Names, Old_IDs, New_IDs : out Sequence;
      S                       : out Script;
      Last                    : out Natural;
      Method                  : Algorithm := Histogram)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Frames);
      procedure Prove_Bytes
      with
        Ghost,
        Pre  =>
          Line_Interning.Indexed (Old, A)
          and then Frames (Old, A)
          and then Line_Interning.Indexed (New_Text, B)
          and then Frames (New_Text, B)
          and then Names'First = 1
          and then Names'Last = A'Last + B'Last
          and then Old_IDs'First = 1
          and then Old_IDs'Last = A'Last
          and then New_IDs'First = 1
          and then New_IDs'Last = B'Last
          and then Line_Interning.Equivalent (Old, New_Text, A, B, Names)
          and then (for all I in Old_IDs'Range => Old_IDs (I) = Names (I))
          and then (for all I in New_IDs'Range =>
                      New_IDs (I) = Names (A'Last + I))
          and then S'First = 1
          and then Last <= S'Length
          and then Last <= A'Last + B'Last
          and then Describes (Old_IDs, New_IDs, S (1 .. Last)),
        Post => Byte_Path (Old, New_Text, A, B, S (1 .. Last))
      is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", Byte_Path);
      begin
         for I in 1 .. Last loop
            if S (I).Kind = Keep then
               pragma
                 Assert
                   (Names (S (I).Source + 1)
                      = Names (A'Last + S (I).Target + 1));
               Equal_Keys
                 (Old, New_Text, A, B, S (I).Source + 1, S (I).Target + 1);
            end if;
            pragma
              Loop_Invariant
                (for all K in 1 .. I =>
                   (if S (K).Kind = Keep
                    then
                      Old (A (S (K).Source) + 1 .. A (S (K).Source + 1))
                      = New_Text
                          (B (S (K).Target) + 1 .. B (S (K).Target + 1))));
         end loop;
      end Prove_Bytes;
   begin
      Split_Input (Old, A);
      Split_Input (New_Text, B);
      Line_Interning.Intern (Old, New_Text, A, B, Names);
      Old_IDs := (others => 0);
      New_IDs := (others => 0);
      for I in Old_IDs'Range loop
         Old_IDs (I) := Names (I);
         pragma
           Loop_Invariant (for all K in 1 .. I => Old_IDs (K) = Names (K));
      end loop;
      for I in New_IDs'Range loop
         New_IDs (I) := Names (A'Last + I);
         pragma
           Loop_Invariant
             (for all K in 1 .. I => New_IDs (K) = Names (A'Last + K));
      end loop;
      if Method = Myers then
         --  Match spark-diff's default trace depth for shortest scripts.
         Line_Shortest_Scripts.Optimal_Script (Old_IDs, New_IDs, 256, S, Last);
      else
         Line_Readable_Diffs.Readable.Diff
           (Old_IDs,
            New_IDs,
            (if Method = Patience
             then Line_Readable_Diffs.Anchors.Patience
             else Line_Readable_Diffs.Anchors.Histogram),
            S,
            Last);
      end if;
      Prove_Bytes;
   end Compare;
end Text_Diffs;
