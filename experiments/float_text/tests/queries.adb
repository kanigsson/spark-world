with Ada.Text_IO; use Ada.Text_IO;
with Float_Text;  use Float_Text;
with Float_Text.Reference;
with Float_Text.Codec;
with Float_Text.Unrounded;
with Float_Text.Zmij;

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
            when 'F'             =>
               Put_Line (Codec.Format (P, Bits'Value (Arg)));

            when 'Z'             =>
               Put_Line (Zmij.Format (P, Bits'Value (Arg)));

            when 'C'             =>
               Put_Line (Unrounded.Format (P, Bits'Value (Arg)));

            when 'f'             =>
               Put_Line (Reference.Format (P, Bits'Value (Arg)));

            when 'p' | 'P' | 'c' =>
               declare
                  R : constant Parse_Result :=
                    (if Line (2) = 'P'
                     then Codec.Parse (P, Arg)
                     elsif Line (2) = 'c'
                     then Unrounded.Parse (P, Arg)
                     else Reference.Parse (P, Arg));
               begin
                  case R.Status is
                     when Ok     =>
                        Put_Line (R.Raw'Image (2 .. R.Raw'Image'Last));

                     when others =>
                        Put_Line (R.Status'Image);
                  end case;
               end;

            when others          =>
               raise Program_Error;
         end case;
      end;
   end loop;
end Queries;
