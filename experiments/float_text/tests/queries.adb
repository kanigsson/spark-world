with Ada.Text_IO; use Ada.Text_IO;
with Float_Text;  use Float_Text;
with Float_Text.Reference;

procedure Queries is
begin
   while not End_Of_File loop
      declare
         Line : constant String := Get_Line;
         P    : constant Precision :=
           (if Line (1) = 's' then Binary32 else Binary64);
         Arg  : constant String := Line (3 .. Line'Last);
      begin
         case Line (2) is
            when 'f'    =>
               Put_Line (Reference.Format (P, Bits'Value (Arg)));

            when 'p'    =>
               declare
                  R : constant Parse_Result := Reference.Parse (P, Arg);
               begin
                  case R.Status is
                     when Ok     =>
                        Put_Line (R.Raw'Image (2 .. R.Raw'Image'Last));

                     when others =>
                        Put_Line (R.Status'Image);
                  end case;
               end;

            when others =>
               raise Program_Error;
         end case;
      end;
   end loop;
end Queries;
