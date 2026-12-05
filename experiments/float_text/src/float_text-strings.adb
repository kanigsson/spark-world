with Float_Text.Arithmetic; use Float_Text.Arithmetic;

package body Float_Text.Strings
  with SPARK_Mode
is
   subtype Wide is Long_Long_Integer;
   --  Even after cancellation against every character of an Ada String,
   --  a saturated exponent lies outside both supported formats.
   Limit : constant Wide := Wide (Natural'Last) + 401;
   function Digit (C : Character) return Natural
   is (Character'Pos (C) - Character'Pos ('0'))
   with Pre => C in '0' .. '9', Post => Digit'Result <= 9;

   function Scan (S : String) return Numeral is
      N            : Numeral;
      Start        : constant Natural := Syntax.After_Sign (S, 0);
      Pos          : Natural := Start;
      Before       : Natural;
      Leading      : Natural := 0;
      Exp          : Wide range 0 .. Limit := 0;
      Exp_Negative : Boolean := False;

      procedure Mantissa_Digits
      with
        --  Each valid fraction calls this loop twice. Inlining keeps the
        --  digit count and prefix in registers across both runs.
        Inline_Always,
        Pre  =>
          Pos <= S'Length
          and Leading <= Pos
          and N.Lead < Bound (N.Count)
          and N.Lead < 10**18
          and (N.Count = 0 or N.Lead > 0)
          and (N.Count = 0
               or else (N.First in S'Range
                        and then N.Last in N.First .. S'Last
                        and then N.Last - S'First < Pos)),
        Post =>
          Pos = Syntax.After_Digits (S, Pos'Old)
          and Leading <= Pos
          and N.Lead < Bound (N.Count)
          and N.Lead < 10**18
          and (N.Count = 0 or N.Lead > 0)
          and (N.Count = 0
               or else (N.First in S'Range
                        and then N.Last in N.First .. S'Last
                        and then N.Last - S'First < Pos))
          and N.Negative = N.Negative'Old
          and ((N.Count = 0)
               = (N.Count'Old = 0 and then Syntax.All_Zero (S, Pos'Old, Pos)))
      is
         Stop : constant Natural := Syntax.After_Digits (S, Pos)
         with Ghost;
      begin
         if Pos = S'Length then
            return;
         end if;
         for J in S'First + Pos .. S'Last loop
            pragma Loop_Invariant (Pos = J - S'First);
            pragma
              Loop_Invariant
                (Pos in Pos'Loop_Entry .. Stop and Leading <= Pos);
            pragma
              Loop_Invariant
                (N.Lead < Bound (N.Count)
                   and N.Lead < 10**18
                   and (N.Count = 0 or N.Lead > 0));
            pragma
              Loop_Invariant
                (N.Count = 0
                   or else (N.First in S'Range
                            and then N.Last in N.First .. S'Last
                            and then N.Last - S'First < Pos));
            pragma
              Loop_Invariant
                ((N.Count = 0)
                   = (N.Count'Loop_Entry = 0
                      and then Syntax.All_Zero (S, Pos'Loop_Entry, Pos)));
            exit when S (J) not in '0' .. '9';
            declare
               C : constant Character := S (J);
            begin
               if N.Count = 0 and then C = '0' then
                  Leading := Leading + 1;
               else
                  if N.Count = 0 then
                     N.First := J;
                  end if;
                  N.Last := J;
                  if N.Count < 18 then
                     Next_Bound (N.Count);
                     N.Lead := N.Lead * 10 + Bits (Digit (C));
                     N.Count := N.Count + 1;
                  else
                     N.Tail := N.Tail or C /= '0';
                  end if;
               end if;
               Pos := Pos + 1;
            end;
         end loop;
      end Mantissa_Digits;
   begin
      N.Negative := S'Length > 0 and then S (S'First) = '-';
      Mantissa_Digits;
      Before := Pos - Start;
      if Pos < S'Length and then S (S'First + Pos) = '.' then
         Pos := Pos + 1;
         declare
            Frac : constant Natural := Pos;
         begin
            Mantissa_Digits;
            if Before = 0 and then Pos = Frac then
               return (others => <>);
            end if;
         end;
      elsif Before = 0 then
         return (others => <>);
      end if;

      pragma Assert ((N.Count = 0) = Syntax.Zero_Mantissa (S));

      if Pos < S'Length then
         if S (S'First + Pos) not in 'e' | 'E' then
            return (others => <>);
         end if;
         Pos := Pos + 1;
         Exp_Negative := Pos < S'Length and then S (S'First + Pos) = '-';
         Pos := Syntax.After_Sign (S, Pos);
         if Pos = S'Length then
            return (others => <>);
         end if;
         declare
            Stop : constant Natural := Syntax.After_Digits (S, Pos)
            with Ghost;
         begin
            while Syntax.Digit_At (S, Pos) loop
               pragma Loop_Invariant (Pos in Pos'Loop_Entry .. Stop);
               pragma Loop_Variant (Increases => Pos);
               Exp :=
                 Wide'Min (Limit, Exp * 10 + Wide (Digit (S (S'First + Pos))));
               Pos := Pos + 1;
            end loop;
            if Pos /= S'Length then
               return (others => <>);
            end if;
         end;
      end if;
      N.Valid := True;
      declare
         Order : constant Wide :=
           Wide (Before)
           - Wide (Leading)
           - 1
           + (if Exp_Negative then -Exp else Exp);
      begin
         N.Order := Integer (Wide'Max (-400, Wide'Min (400, Order)));
      end;
      return N;
   end Scan;

   function Coordinates
     (P : Precision; S : String; N : Numeral) return Coordinate
   is
      Floor     : Valid_Big_Integer := 0;
      Sticky    : Boolean := False;
      Remaining : Integer range -1 .. 1475 :=
        Integer'Max (-1, N.Order + Exact.Places (P));
   begin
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
      return (Floor * 10**(Remaining + 1), Sticky);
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

   function Decimal_Digits (Value : Bits) return String is
      D : String (1 .. 20) := [others => '0'];
      V : Bits := Value;
   begin
      for J in reverse D'Range loop
         pragma Loop_Invariant (for all C of D => C in '0' .. '9');
         pragma Loop_Invariant (V = Drop_Digits (Value, D'Last - J));
         pragma Loop_Invariant (J = D'Last or else V > 0);
         pragma
           Loop_Invariant
             (if J = 19
                then V <= Bits'Last / 10
                elsif J <= 18
                then V < Bound (J));
         pragma
           Loop_Invariant
             (for all K in J + 1 .. D'Last =>
                D (K) = Last_Digit (Drop_Digits (Value, D'Last - K)));
         D (J) := Last_Digit (V);
         if J in 2 .. 18 then
            Next_Bound (J - 1);
         end if;
         V := V / 10;
         if V = 0 then
            return D (J .. D'Last);
         end if;
      end loop;
      return D;
   end Decimal_Digits;

   procedure Digit_Run (S : String; First, Stop : Natural)
   with
     Ghost,
     Pre  =>
       First <= Stop
       and then Stop <= S'Length
       and then (for all J in First .. Stop - 1 => Syntax.Digit_At (S, J))
       and then not Syntax.Digit_At (S, Stop),
     Post => Syntax.After_Digits (S, First) = Stop
   is
      Actual : constant Natural := Syntax.After_Digits (S, First);
   begin
      if Actual < Stop then
         pragma Assert (Syntax.Digit_At (S, Actual));
      elsif Actual > Stop then
         pragma Assert (Syntax.Digit_At (S, Stop));
      end if;
   end Digit_Run;

   function Zero_Image (Negative : Boolean) return String is
   begin
      if Negative then
         Digit_Run ("-0", 1, 2);
         return "-0";
      else
         Digit_Run ("0", 0, 1);
         return "0";
      end if;
   end Zero_Image;

   --  Establish the grammar from the three maximal digit runs. The caller
   --  supplies the numeric meaning of the coefficient and exponent digits.
   function Assemble
     (Negative : Boolean; D, Exp : String; Exp_Negative : Boolean)
      return String
   with
     Pre  =>
       D'Length in 1 .. Exact.Capacity
       and then Exp'Length <= 20
       and then (for all C of D => C in '0' .. '9')
       and then (for all C of Exp => C in '0' .. '9'),
     Post =>
       Assemble'Result = Join_Fields (Negative, D, Exp, Exp_Negative)
       and then Syntax.Valid (Assemble'Result)
       and then Assemble'Result'Length > 0
       and then ((Assemble'Result (Assemble'Result'First) = '-') = Negative)
   is
      Sign      : constant Natural := Boolean'Pos (Negative);
      Last      : constant Positive :=
        Sign + D'Length + Boolean'Pos (D'Length > 1);
      Has_Exp   : constant Boolean := Exp'Length > 0;
      Exp_Start : constant Natural :=
        Last + Boolean'Pos (Has_Exp) + Boolean'Pos (Has_Exp and Exp_Negative);
      R         : constant String (1 .. Exp_Start + Exp'Length) :=
        Join_Fields (Negative, D, Exp, Exp_Negative);
   begin
      Digit_Run (R, Sign, Sign + 1);
      if D'Length > 1 then
         Digit_Run (R, Sign + 2, Last);
      end if;
      pragma Assert (Syntax.After_Sign (R, 0) = Sign);
      pragma Assert (Syntax.Mantissa (R).Last = Last);
      if Has_Exp then
         Digit_Run (R, Exp_Start, R'Length);
         pragma Assert (Syntax.After_Sign (R, Last + 1) = Exp_Start);
      end if;
      return R;
   end Assemble;

   function Scientific
     (Negative : Boolean; Digits_Text : String; K : Integer) return String
   is
      E   : constant Wide := Adjusted_Exponent (K, Digits_Text'Length);
      Exp : constant String :=
        (if E = 0 then "" else Decimal_Digits (Bits (abs E)));
   begin
      return Assemble (Negative, Digits_Text, Exp, E < 0);
   end Scientific;
end Float_Text.Strings;
