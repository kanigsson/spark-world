with Ada.Command_Line;     use Ada.Command_Line;
with Ada.Text_IO;
with Bench_Timing;         use Bench_Timing;
with Character_Diffs;      use Character_Diffs;
with Character_Alignments; use Character_Alignments;
with Character_Distances;  use Character_Distances;
with Character_Bit_Vectors;
with Character_Correspondence;
with Character_Subsequences;
with Character_Anchors;
with Character_Readable;
with Character_Shortest_Scripts;

procedure Measure is
   Method   : constant String := Argument (1);
   N        : constant Positive := Positive'Value (Argument (2));
   Runs     : constant Positive := Positive'Value (Argument (3));
   Workload : constant String := Argument (4);
   A, B     : Sequence (1 .. N);
   Result   : Long_Long_Integer := 0;
   Clock    : Stopwatch := Started;

   procedure Alignment_Test (Mode : Algorithm) is
      Steps : Moves (1 .. 2 * N);
      Item  : Alignment;
   begin
      for R in 1 .. Runs loop
         Align (A, B, Mode, (2, -1, 1), Steps, Item);
         Result := Result + Item.Value;
      end loop;
   end Alignment_Test;

   procedure Correspondence_Test (Batch : Boolean) is
      use Character_Correspondence;
      Map      : Table (1 .. (if Batch then N else 0), 0 .. N);
      Cut      : Choices (0 .. N);
      Distance : Natural;
   begin
      for R in 1 .. Runs loop
         if Batch then
            Analyze_All (A, B, Map, Distance);
         end if;
         for X in 1 .. N loop
            if Batch then
               Read_Row (Map, X, Cut);
            else
               Analyze (A, B, X, Cut, Distance);
            end if;
            Result :=
              Result + Score (Distance) + Classification'Pos (Classify (Cut));
         end loop;
      end loop;
   end Correspondence_Test;

   procedure Script_Test is
      S    : Script (1 .. 2 * N);
      Last : Natural;
   begin
      for R in 1 .. Runs loop
         if Method = "myers" then
            Character_Shortest_Scripts.Myers (A, B, S, Last);
         else
            Character_Readable.Diff
              (A,
               B,
               (if Method = "patience"
                then Character_Anchors.Patience
                else Character_Anchors.Histogram),
               S,
               Last);
         end if;
         Result := Result + Score (Last);
      end loop;
   end Script_Test;
begin
   if Workload = "near" then
      for I in A'Range loop
         A (I) :=
           Character'Val (Character'Pos ('a') + (I / 13 + I mod 3) mod 7);
         B (I) := (if I mod 53 = 0 then 'z' else A (I));
      end loop;
   elsif Workload = "reverse" then
      for I in A'Range loop
         A (I) := Character'Val (32 + (I * 29 + I / 17) mod 83);
         B (N - I + 1) := A (I);
      end loop;
   else
      raise Constraint_Error with Workload;
   end if;
   Report ("input construction", Elapsed (Clock));
   Clock := Started;
   if Method = "bit_vectors" then
      declare
         P : constant Character_Bit_Vectors.Pattern :=
           Character_Bit_Vectors.Compile (A);
      begin
         Report ("pattern construction", Elapsed (Clock));
         Clock := Started;
         for R in 1 .. Runs loop
            Result := Result + Score (Character_Bit_Vectors.Distance (P, B));
         end loop;
      end;
   elsif Method = "reference" or else Method = "ukkonen" then
      for R in 1 .. Runs loop
         Result :=
           Result
           + Score
               ((if Method = "reference"
                 then Reference (A, B, Levenshtein)
                 else Ukkonen (A, B, N / 53)));
      end loop;
   elsif Method = "needleman_wunsch" then
      Alignment_Test (Needleman_Wunsch);
   elsif Method = "smith_waterman" then
      Alignment_Test (Smith_Waterman);
   elsif Method = "myers"
     or else Method = "patience"
     or else Method = "histogram"
   then
      Script_Test;
   elsif Method = "all_lines" or else Method = "per_line" then
      Correspondence_Test (Method = "all_lines");
   elsif Method = "hirschberg" then
      declare
         L    : Matches (1 .. N);
         Last : Natural;
      begin
         for R in 1 .. Runs loop
            Character_Subsequences.Hirschberg (A, B, L, Last);
            Result := Result + Score (Last);
         end loop;
      end;
   else
      raise Constraint_Error with Method;
   end if;
   Report ("comparison", Elapsed (Clock), Runs);
   Ada.Text_IO.Put_Line ("checksum" & Result'Image);
   declare
      use Ada.Text_IO;
      Status : File_Type;
   begin
      Open (Status, In_File, "/proc/self/status");
      while not End_Of_File (Status) loop
         declare
            Line : constant String := Get_Line (Status);
         begin
            if Line'Length >= 6 and then Line (1 .. 6) = "VmHWM:" then
               Put_Line (Line);
               exit;
            end if;
         end;
      end loop;
      Close (Status);
   end;
end Measure;
