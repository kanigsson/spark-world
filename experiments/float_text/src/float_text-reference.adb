with Float_Text.Exact;
with Float_Text.Strings;

package body Float_Text.Reference
  with SPARK_Mode
is
   function Decimal_Digits (Value : Exact.Big.Valid_Big_Integer) return String
   with
     Pre  =>
       Exact.Big.">=" (Value, 0) and Exact.Big."<" (Value, Exact.Ceiling),
     Post =>
       Decimal_Digits'Result'Length in 1 .. Exact.Capacity
       and then (for all C of Decimal_Digits'Result => C in '0' .. '9')
   is
      use Exact.Big;
      V : Valid_Big_Integer := Value;
      D : String (1 .. Exact.Capacity) := [others => '0'];
   begin
      for J in reverse D'Range loop
         pragma Loop_Invariant (for all C of D => C in '0' .. '9');
         pragma Loop_Invariant (V >= 0 and V < Big_Integer'(10)**J);
         D (J) := Character'Val (Character'Pos ('0') + To_Integer (V mod 10));
         V := V / 10;
         if V = 0 then
            return D (J .. D'Last);
         end if;
      end loop;
      pragma Assert (V = 0);
      return D;
   end Decimal_Digits;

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
         Image : constant String := Decimal_Digits (D.Coefficient);
      begin
         return Strings.Scientific (Negative, Image, D.Exponent);
      end;
   end Format;

   function Parse (P : Precision; Text : String) return Parse_Result is
      N : constant Strings.Numeral := Strings.Scan (Text);
   begin
      if not N.Valid then
         return (Status => Invalid);
      elsif N.Count = 0 then
         return Strings.Signed_Result (P, N.Negative, 0);
      end if;
      declare
         V : constant Strings.Coordinate := Strings.Coordinates (P, Text, N);
      begin
         return
           Strings.Signed_Result
             (P, N.Negative, Exact.Round (P, V.Floor, V.Sticky));
      end;
   end Parse;
end Float_Text.Reference;
