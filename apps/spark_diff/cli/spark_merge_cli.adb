with Ada.Command_Line;      use Ada.Command_Line;
with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Text_File_IO;          use Text_File_IO;
with Line_Alignments;
with Text_Merges;
with Merge_Analysis;        use Merge_Analysis;
with Text_Lines;

procedure Spark_Merge_Cli is
   Analyze_Mode   : Boolean := False;
   Select_Path    : Selection := Report;
   Show           : Output := Merged;
   Limit          : Positive := 1_000_000;
   Explicit_Limit : Boolean := False;
   procedure Help is
   begin
      Ada.Text_IO.Put_Line ("Usage: spark-merge [--] BASE LEFT RIGHT");
      Ada.Text_IO.Put_Line
        ("Write the three-way line merge to stdout. '-' reads stdin once.");
      Ada.Text_IO.Put_Line
        ("Conflicts include LEFT, BASE and RIGHT. Inputs are read only.");
      Ada.Text_IO.Put_Line
        ("  --analyze [--limit=N]  classify all shortest alignments");
      Ada.Text_IO.Put_Line
        ("  --witness=clean-1|clean-2|conflict [--left-patch|--right-patch]");
      Ada.Text_IO.Put_Line
        ("Analysis exits 0 on a completed report or witness, 2 otherwise.");
      Ada.Text_IO.Put_Line ("Exit: 0 clean, 1 conflicts, 2 trouble.");
   end Help;

   procedure Process (Base, Left, Right : String) is
      --  Exact alignment and the byte paths use temporary arrays scaled to
      --  line count. Give the worker its own stack instead of depending on
      --  the process main-stack limit for large or newline-dense inputs.
      Lines : constant Natural :=
        Natural'Max
          (Text_Lines.Line_Count (Base),
           Natural'Max
             (Text_Lines.Line_Count (Left), Text_Lines.Line_Count (Right)));
      Bytes : constant Natural :=
        Natural'Max (Base'Length, Natural'Max (Left'Length, Right'Length));
      task Worker
        with Storage_Size => 2**20 + 160 * Lines + 8 * Bytes is
         entry Run;
      end Worker;
      task body Worker is
      begin
         accept Run do
            if Analyze_Mode then
               Analyze (Base, Left, Right, Select_Path, Show, Limit);
            else
               declare
                  Result : constant Text_Merges.Merge_Result :=
                    Text_Merges.Merge (Base, Left, Right);
               begin
                  Print (Result.Bytes);
                  if Result.Conflicted then
                     Set_Exit_Status (1);
                  end if;
               end;
            end if;
         end Run;
      end Worker;
   begin
      Worker.Run;
   end Process;

   Names      : array (1 .. 3) of Unbounded_String;
   Count      : Natural := 0;
   Options    : Boolean := True;
   Stdin_Seen : Boolean := False;
begin
   for I in 1 .. Argument_Count loop
      declare
         A : constant String := Argument (I);
      begin
         if Options and then A = "--help" then
            Help;
            return;
         elsif Options and then A = "--analyze" then
            Analyze_Mode := True;
         elsif Options and then A'Length > 8 and then A (1 .. 8) = "--limit="
         then
            if Explicit_Limit then
               raise Constraint_Error with "choose one limit";
            end if;
            Explicit_Limit := True;
            Limit := Positive'Value (A (9 .. A'Last));
         elsif Options
           and then A
                    in "--witness=clean-1"
                     | "--witness=clean-2"
                     | "--witness=conflict"
         then
            if Select_Path /= Report then
               raise Constraint_Error with "choose one witness";
            end if;
            Select_Path :=
              (if A = "--witness=clean-1"
               then Clean_1
               elsif A = "--witness=clean-2"
               then Clean_2
               else Conflict);
         elsif Options and then A in "--left-patch" | "--right-patch" then
            if Show /= Merged then
               raise Constraint_Error with "choose one patch";
            end if;
            Show := (if A = "--left-patch" then Left_Patch else Right_Patch);
         elsif Options and then A = "--" then
            Options := False;
         elsif Options and then A'Length > 1 and then A (A'First) = '-' then
            raise Constraint_Error with "unknown option: " & A;
         else
            if Count = 3 then
               raise Constraint_Error with "expected BASE LEFT RIGHT";
            end if;
            if A = "-" and then Stdin_Seen then
               raise Constraint_Error with "stdin may be used only once";
            end if;
            Stdin_Seen := Stdin_Seen or else A = "-";
            Count := Count + 1;
            Names (Count) := To_Unbounded_String (A);
         end if;
      end;
   end loop;
   if not Analyze_Mode and then (Select_Path /= Report or Explicit_Limit) then
      raise Constraint_Error with "expected --analyze";
   elsif Show /= Merged and then Select_Path = Report then
      raise Constraint_Error with "expected --witness";
   end if;
   if Count /= 3 then
      raise Constraint_Error with "expected BASE LEFT RIGHT";
   end if;
   declare
      Base  : constant String :=
        Load (To_String (Names (1)), Line_Alignments.Max_Bytes);
      Left  : constant String :=
        Load (To_String (Names (2)), Line_Alignments.Max_Bytes);
      Right : constant String :=
        Load (To_String (Names (3)), Line_Alignments.Max_Bytes);
   begin
      Process (Base, Left, Right);
   end;
exception
   when E : others =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "spark-merge: " & Ada.Exceptions.Exception_Message (E));
      Set_Exit_Status (2);
end Spark_Merge_Cli;
