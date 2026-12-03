with Ada.Text_IO;       use Ada.Text_IO;
with Character_Diffs;   use Character_Diffs;
with Character_Anchors; use Character_Anchors;
with Character_Readable;

procedure Readable_CLI is
begin
   while not End_Of_File loop
      declare
         A    : constant Sequence := Sequence (Get_Line);
         B    : constant Sequence := Sequence (Get_Line);
         Map  : Character_Readable.Pairing (1 .. A'Length);
         S    : Script (1 .. A'Length + B'Length);
         Last : Natural;
      begin
         for Method in Style loop
            Character_Readable.Match (A, B, Method, Map);
            Character_Readable.Diff (A, B, Method, S, Last);
            if not Describes (A, B, S (1 .. Last))
              or else Apply (S (1 .. Last), A) /= B
            then
               raise Program_Error with "script replay";
            end if;
            for E of S (1 .. Last) loop
               if (E.Kind = Keep and then Map (E.Source + 1) /= E.Target + 1)
                 or else (E.Kind = Delete and then Map (E.Source + 1) /= 0)
               then
                  raise Program_Error with "lost alignment";
               end if;
            end loop;
            for V of Map loop
               Put (V'Image);
            end loop;
            New_Line;
         end loop;
      end;
   end loop;
end Readable_CLI;
