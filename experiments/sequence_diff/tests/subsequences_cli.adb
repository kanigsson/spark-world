with Ada.Text_IO;            use Ada.Text_IO;
with Character_Diffs;        use Character_Diffs;
with Character_Subsequences; use Character_Subsequences;

procedure Subsequences_CLI is
begin
   while not End_Of_File loop
      declare
         A      : constant Sequence := Sequence (Get_Line);
         B      : constant Sequence := Sequence (Get_Line);
         Pairs  : Matches (1 .. Natural'Min (A'Length, B'Length));
         Length : Natural;
      begin
         Hirschberg (A, B, Pairs, Length);
         Put (Length'Image);
         for P of Pairs (1 .. Length) loop
            Put (P.X'Image & P.Y'Image);
         end loop;
         New_Line;
      end;
   end loop;
end Subsequences_CLI;
