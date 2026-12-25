with Ada.Text_IO; use Ada.Text_IO;
with GNAT.Regpat; use GNAT.Regpat;

procedure Grid is
begin
   while not End_Of_File loop
      declare
         Pat : constant String := Get_Line;
         S   : constant String := Get_Line;
         P   : constant Pattern_Matcher := Compile (Pat);
         M   : Match_Array (0 .. 0);
      begin
         Match (P, S, M);
         Put_Line (Boolean'Image (Match (Pat, S)) & " "
                   & Boolean'Image (Match (P, S)) & " "
                   & M (0).First'Image & " " & M (0).Last'Image);
      end;
   end loop;
end Grid;
