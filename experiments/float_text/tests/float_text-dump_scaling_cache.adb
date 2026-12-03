with Ada.Text_IO;
with Float_Text.Powers;
with Float_Text.Exponents;
with Float_Text.Scaling;

procedure Float_Text.Dump_Scaling_Cache is
begin
   for Q in Powers.Decimal_Power loop
      declare
         C : constant Scaling.Power := Scaling.Cached (Q);
      begin
         Ada.Text_IO.Put_Line
           ("power "
            & Q'Image
            & " "
            & C.High'Image
            & " "
            & C.Correction'Image
            & " "
            & Exponents.Log2_Pow10 (Q)'Image);
      end;
   end loop;
   for E in Exponents.Binary_Exponent loop
      Ada.Text_IO.Put_Line
        ("grid "
         & E'Image
         & " "
         & Exponents.Cox_Power (E, False)'Image
         & " "
         & Exponents.Cox_Power (E, True)'Image);
   end loop;
   for P in Precision loop
      for Q in Powers.Decimal_Power loop
         for Z in 4 .. 63 loop
            declare
               G : constant Exponents.Prefix_Grid :=
                 Exponents.Parser_Grid (P, Q, Z);
            begin
               Ada.Text_IO.Put_Line
                 ("prefix "
                  & Precision'Pos (P)'Image
                  & " "
                  & Q'Image
                  & " "
                  & Z'Image
                  & " "
                  & G.Field'Image
                  & " "
                  & G.Shift'Image);
            end;
         end loop;
      end loop;
   end loop;
end Float_Text.Dump_Scaling_Cache;
