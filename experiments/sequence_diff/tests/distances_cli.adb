with Ada.Text_IO;         use Ada.Text_IO;
with Character_Diffs;     use Character_Diffs;
with Character_Bit_Vectors;
with Character_Distances; use Character_Distances;

--  Line triples allow the differential suite to exercise many pairs per process.

procedure Distances_CLI is
begin
   while not End_Of_File loop
      declare
         A     : constant Sequence := Sequence (Get_Line);
         B     : constant Sequence := Sequence (Get_Line);
         Limit : constant Character_Diffs.Count :=
           Character_Diffs.Count'Value (Get_Line);
      begin
         Put_Line
           (Reference (A, B, Insert_Delete)'Image
            & " "
            & Reference (A, B, Levenshtein)'Image
            & " "
            & Ukkonen (A, B, Limit)'Image
            & " "
            & Character_Bit_Vectors.Distance
                (Character_Bit_Vectors.Compile (A), B)'Image);
      end;
   end loop;
end Distances_CLI;
