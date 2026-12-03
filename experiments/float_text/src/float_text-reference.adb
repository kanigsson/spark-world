with Float_Text.Exact;
with Float_Text.Strings;

package body Float_Text.Reference
  with SPARK_Mode
is
   function Format (P : Precision; Raw : Bits) return String is
      Negative : constant Boolean := Raw >= Sign_Bit (P);
      Mag      : constant Bits :=
        (if Negative then Raw - Sign_Bit (P) else Raw);
   begin
      if Mag = 0 then
         return (if Negative then "-0" else "0");
      end if;
      declare
         D     : constant Exact.Decimal := Exact.Shortest (P, Mag);
         Image : constant String := Exact.Big.To_String (D.Coefficient);
      begin
         return
           Strings.Scientific (Negative, Image (2 .. Image'Last), D.Exponent);
      end;
   end Format;

   function Parse (P : Precision; Text : String) return Parse_Result is
      N      : constant Strings.Numeral := Strings.Scan (Text);
      Floor  : Exact.Big.Valid_Big_Integer;
      Sticky : Boolean;
   begin
      if not N.Valid then
         return (Status => Invalid);
      elsif N.Count = 0 then
         return Strings.Signed_Result (P, N.Negative, 0);
      end if;
      Strings.Coordinates (P, Text, N, Floor, Sticky);
      return
        Strings.Signed_Result (P, N.Negative, Exact.Round (P, Floor, Sticky));
   end Parse;
end Float_Text.Reference;
