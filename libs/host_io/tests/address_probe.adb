with Ada.Text_IO;       use Ada.Text_IO;
with Network_Addresses; use Network_Addresses;

procedure Address_Probe is
begin
   while not End_Of_File loop
      declare
         R : constant Parse_Result := Parse (Get_Line);
      begin
         if R.Valid then
            pragma Assert (Parse (Image (R.Value)) = R);
            Put_Line (Image (R.Value));
         else
            Put_Line ("invalid");
         end if;
      end;
   end loop;
end Address_Probe;
