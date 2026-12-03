with Ada.Text_IO;            use Ada.Text_IO;
with Character_Diffs;        use Character_Diffs;
with Character_Subsequences; use Character_Subsequences;

with Character_Shortest_Scripts;

procedure Subsequences_CLI is
begin
   while not End_Of_File loop
      declare
         A            : constant Sequence := Sequence (Get_Line);
         B            : constant Sequence := Sequence (Get_Line);
         Pairs        : Matches (1 .. Natural'Min (A'Length, B'Length));
         Length, Last : Natural;
         S            : Script (1 .. A'Length + B'Length);
      begin
         Hirschberg (A, B, Pairs, Length);
         Character_Shortest_Scripts.Myers (A, B, S, Last);
         if not Describes (A, B, S (1 .. Last))
           or else Apply (S (1 .. Last), A) /= B
         then
            raise Program_Error with "Myers replay";
         end if;
         Put (Edit_Cost (S (1 .. Last))'Image & Length'Image);
         for P of Pairs (1 .. Length) loop
            Put (P.X'Image & P.Y'Image);
         end loop;
         New_Line;
      end;
   end loop;
end Subsequences_CLI;
