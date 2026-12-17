package body Review_Assembly.Diffs
  with SPARK_Mode
is
   --  Every nonempty interval of a byte path advances at least one side.
   procedure Check_Run (S : Script; G : Hunk)
   with
     Ghost,
     Pre  =>
       G.First in S'Range
       and then G.Last in G.First .. S'Last
       and then (for all I in S'Range =>
                   S (I).Source <= Review_Text.Max_Input
                   and then S (I).Target <= Review_Text.Max_Input
                   and then (if I < S'Last
                             then
                               Source_After (S (I)) = S (I + 1).Source
                               and then Target_After (S (I))
                                        = S (I + 1).Target)),
     Post => Valid_Run (S, G)
   is
   begin
      for I in G.First .. G.Last loop
         pragma Loop_Invariant (S (I).Source >= S (G.First).Source);
         pragma Loop_Invariant (S (I).Target >= S (G.First).Target);
      end loop;
   end Check_Run;

   procedure Build
     (Info          : File_Info;
      Old, New_Text : String;
      A, B          : Text_Lines.Boundaries;
      S             : Script;
      Context       : Natural;
      Visible       : out Mask;
      H             : out Hunks;
      Last          : out Natural;
      Result        : in out Block)
   is
      pragma
        Annotate
          (GNATprove,
           Unhide_Info,
           "Expression_Function_Body",
           Text_Diffs.Byte_Path);
      procedure Check_Hunks (Groups : Hunks)
      with
        Ghost,
        Pre  =>
          Text_Diffs.Byte_Path (Old, New_Text, A, B, S)
          and then Old'Length <= Review_Text.Max_Input
          and then New_Text'Length <= Review_Text.Max_Input
          and then Visible'Length = S'Length
          and then Covers (Visible, Groups),
        Post => Ordered (S, Groups)
      is
         pragma
           Annotate
             (GNATprove,
              Unhide_Info,
              "Expression_Function_Body",
              Text_Diffs.Byte_Path);
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", Valid_Run);
      begin
         for I in Groups'Range loop
            Check_Run (S, Groups (I));
            pragma
              Loop_Invariant
                (for all J in 1 .. I => Valid_Run (S, Groups (J)));
         end loop;
      end Check_Hunks;
   begin
      Mark (S, Context, Visible);
      Group (Visible, H, Last);
      Check_Hunks (H (1 .. Last));
      Result.Items := new Rows (1 .. Capacity (S, H (1 .. Last)));
      Build_File
        (Info,
         Old,
         New_Text,
         A,
         B,
         S,
         H (1 .. Last),
         Result.Items.all,
         Result.Last);
   end Build;
end Review_Assembly.Diffs;
