package body Float_Text.Strings
  with SPARK_Mode
is
   subtype Wide is Long_Long_Integer;
   --  Even after cancellation against every character of an Ada String,
   --  a saturated exponent lies outside both supported formats.
   Limit : constant Wide := Wide (Natural'Last) + 401;
   type Phase is (Start, Mantissa, Exponent_Start, Exponent_Digits);
   function Digit (C : Character) return Natural
   is (Character'Pos (C) - Character'Pos ('0'))
   with Pre => C in '0' .. '9', Post => Digit'Result <= 9;

   type Limits is array (Natural range 0 .. 18) of Bits;
   function Decimal_Limits return Limits is
      R : Limits := [others => 1];
   begin
      for J in 1 .. 18 loop
         R (J) := R (J - 1) * 10;
      end loop;
      return R;
   end Decimal_Limits;
   Bound : constant Limits := Decimal_Limits;

   function Scan (S : String) return Numeral is
      N                                   : Numeral;
      State                               : Phase := Start;
      Point, Seen, Exp_Negative, Exp_Seen : Boolean := False;
      Before, Total, Leading              :
        Wide range 0 .. Wide (Natural'Last) := 0;
      Exp                                 : Wide range 0 .. Limit := 0;
   begin
      for J in S'Range loop
         pragma
           Loop_Invariant
             (Before <= Total
                and Leading <= Total
                and Total <= Wide (J - S'First));
         pragma
           Loop_Invariant
             (N.Lead < Bound (N.Count) and (N.Count = 0 or N.Lead > 0));
         pragma
           Loop_Invariant
             (N.Count = 0
                or else (N.First in S'First .. J and N.Last in N.First .. J));
         declare
            C : constant Character := S (J);
         begin
            case State is
               when Start | Mantissa                 =>
                  if State = Start and then C in '+' | '-' then
                     N.Negative := C = '-';
                  elsif C in '0' .. '9' then
                     Seen := True;
                     Total := Total + 1;
                     if not Point then
                        Before := Before + 1;
                     end if;
                     if N.Count = 0 and then C = '0' then
                        Leading := Leading + 1;
                     else
                        if N.Count = 0 then
                           N.First := J;
                        end if;
                        N.Last := J;
                        if N.Count < 18 then
                           N.Lead := N.Lead * 10 + Bits (Digit (C));
                           N.Count := N.Count + 1;
                        else
                           N.Tail := N.Tail or C /= '0';
                        end if;
                     end if;
                  elsif C = '.' and then not Point then
                     Point := True;
                  elsif C in 'e' | 'E' and then Seen then
                     State := Exponent_Start;
                  else
                     return (others => <>);
                  end if;
                  if State = Start then
                     State := Mantissa;
                  end if;

               when Exponent_Start | Exponent_Digits =>
                  if State = Exponent_Start and then C in '+' | '-' then
                     Exp_Negative := C = '-';
                  elsif C in '0' .. '9' then
                     Exp_Seen := True;
                     Exp := Wide'Min (Limit, Exp * 10 + Wide (Digit (C)));
                  else
                     return (others => <>);
                  end if;
                  State := Exponent_Digits;
            end case;
         end;
      end loop;
      N.Valid := Seen and (State = Mantissa or Exp_Seen);
      declare
         Order : constant Wide :=
           Before - Leading - 1 + (if Exp_Negative then -Exp else Exp);
      begin
         N.Order := Integer (Wide'Max (-400, Wide'Min (400, Order)));
      end;
      return N;
   end Scan;

   procedure Coordinates
     (P      : Precision;
      S      : String;
      N      : Numeral;
      Floor  : out Valid_Big_Integer;
      Sticky : out Boolean)
   is
      Remaining : Integer range -1 .. 1475 :=
        Integer'Max (-1, N.Order + Exact.Places (P));
   begin
      Floor := 0;
      Sticky := False;
      for J in N.First .. N.Last loop
         pragma Loop_Invariant (Floor >= 0);
         if S (J) in '0' .. '9' then
            if Remaining < 0 then
               Sticky := Sticky or S (J) /= '0';
            else
               Floor := Floor * 10 + To_Big_Integer (Digit (S (J)));
               Remaining := Remaining - 1;
            end if;
         end if;
      end loop;
      Floor := Floor * 10**(Remaining + 1);
   end Coordinates;

   function Signed_Result
     (P : Precision; Negative : Boolean; Mag : Bits) return Parse_Result is
   begin
      if Mag = Infinity (P) then
         return (Status => Overflow);
      else
         return (Ok, Mag + (if Negative then Sign_Bit (P) else 0));
      end if;
   end Signed_Result;

   function Scientific
     (Negative : Boolean; Digits_Text : String; K : Exact.Grid_Exponent)
      return String
   is
      D   : constant String (1 .. Digits_Text'Length) := Digits_Text;
      E   : constant Wide := Wide (K) + Wide (D'Length) - 1;
      Img : constant String := Wide'Image (abs E);
   begin
      return
        (if Negative then "-" else "")
        & D (1 .. Natural'Min (1, D'Length))
        & (if D'Length > 1 then "." & D (2 .. D'Last) else "")
        & (if E = 0
           then ""
           else (if E < 0 then "e-" else "e") & Img (2 .. Img'Last));
   end Scientific;
end Float_Text.Strings;
