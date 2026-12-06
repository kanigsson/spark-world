package body Unified_Inversion
  with SPARK_Mode
is
   procedure Terminal (Old, Patch : String; S : Cursor) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Step);
   begin
      null;
   end Terminal;

   procedure Open_File (Old, Patch : String; E, F : Positive) is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Step);
   begin
      pragma Assert (File_Headers (Patch, Start).After.Patch = F);
   end Open_File;

   procedure Find_End (Text : String; Before, Last : Natural) is
      E : constant Natural := End_Of_Line (Text, Before);
   begin
      if E < Last then
         pragma Assert (Text (E) /= ASCII.LF);
      elsif E > Last then
         pragma Assert (Text (Last) /= ASCII.LF);
      end if;
   end Find_End;

   procedure Body_Step
     (Old, Patch, Line        : String;
      S                       : Cursor;
      Prefix                  : Tag;
      Next_Source, Next_Patch : Offset)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Step);
      Marked : constant Boolean := Incomplete (Line);
      Last   : constant Natural := S.Patch + 1 + Line'Length;
      E      : constant Natural := Last + Boolean'Pos (Marked);
   begin
      pragma Assert (Patch (S.Patch + 1) = Prefix);
      pragma Assert (Patch (S.Patch + 2 .. Last) = Line);
      for J in S.Patch + 2 .. E - 1 loop
         pragma Assert (Patch (J) = Line (Line'First + (J - (S.Patch + 2))));
         pragma
           Loop_Invariant
             (for all K in S.Patch + 1 .. J => Patch (K) /= ASCII.LF);
      end loop;
      Find_End (Patch, S.Patch, E);
      pragma Assert (Starts (Patch, E, Marker) = Marked);
      pragma Assert (Step (Old, Patch, S) = Data_Line (Old, Patch, S, E));
      if Prefix /= '+' then
         pragma
           Assert
             (Old (S.Source + 1 .. Next_Source) = Patch (S.Patch + 2 .. Last));
      end if;
      pragma
        Assert
          (Data_Line (Old, Patch, S, E).After
             = Following (S, Prefix, Next_Source, Next_Patch, Marked));
   end Body_Step;

   procedure Range_Step
     (Old, Patch : String; S : Cursor; A, B : Span; Last : Offset)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Step);
      Line : constant String := Image (A, B);
   begin
      for J in S.Patch + 1 .. Last - 1 loop
         pragma Assert (Patch (J) = Line (J - S.Patch));
         pragma
           Loop_Invariant
             (for all K in S.Patch + 1 .. J => Patch (K) /= ASCII.LF);
      end loop;
      Find_End (Patch, S.Patch, Last);
      pragma Assert (Based (Patch (S.Patch + 1 .. Last - 1)) = Line);
      Read_Header_Image (Based (Patch (S.Patch + 1 .. Last - 1)), A, B);
      pragma
        Assert (Hunk (Based (Patch (S.Patch + 1 .. Last - 1))) = (True, A, B));
      pragma
        Assert (Step (Old, Patch, S) = Range_Header ((True, A, B), Last, S));
   end Range_Step;
end Unified_Inversion;
