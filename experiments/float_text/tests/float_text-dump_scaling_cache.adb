with Ada.Text_IO;
with Float_Text.Powers;
with Float_Text.Scaling;

procedure Float_Text.Dump_Scaling_Cache is
begin
   for Q in Powers.Decimal_Power loop
      declare
         C : constant Scaling.Power := Scaling.Cached (Q);
      begin
         Ada.Text_IO.Put_Line
           (Q'Image & " " & C.High'Image & " " & C.Correction'Image);
      end;
   end loop;
end Float_Text.Dump_Scaling_Cache;
