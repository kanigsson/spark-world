with Ada.Command_Line;     use Ada.Command_Line;
with Ada.Text_IO;
with Bench_Timing;         use Bench_Timing;
with Character_Diffs;      use Character_Diffs;
with Character_Alignments; use Character_Alignments;
with Character_Distances;  use Character_Distances;

procedure Measure is
   Method : constant String := Argument (1);
   N      : constant Positive := Positive'Value (Argument (2));
   Runs   : constant Positive := Positive'Value (Argument (3));
   A, B   : Sequence (1 .. N);
   Steps  : Moves (1 .. 2 * N);
   Item   : Alignment;
   Result : Long_Long_Integer := 0;
   Clock  : Stopwatch := Started;
begin
   for I in A'Range loop
      A (I) := Character'Val (Character'Pos ('a') + (I / 13 + I mod 3) mod 7);
      B (I) := (if I mod 53 = 0 then 'z' else A (I));
   end loop;
   Report ("input construction", Elapsed (Clock));
   Clock := Started;
   for R in 1 .. Runs loop
      if Method = "reference" then
         Result := Result + Score (Reference (A, B, Levenshtein));
      elsif Method = "ukkonen" then
         Result := Result + Score (Ukkonen (A, B, N / 53));
      else
         Align
           (A,
            B,
            (if Method = "needleman_wunsch"
             then Needleman_Wunsch
             else Smith_Waterman),
            (2, -1, 1),
            Steps,
            Item);
         Result := Result + Item.Value;
      end if;
   end loop;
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
