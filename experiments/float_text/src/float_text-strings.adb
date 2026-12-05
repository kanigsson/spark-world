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

   function Clamp_Order (X : Wide) return Decimal_Order
   is (Integer (Wide'Max (-400, Wide'Min (400, X))))
   with Inline;

   procedure Bounded_Order (Negative : Boolean; X : Wide)
   with
     Ghost,
     Pre  => X >= 0,
     Post =>
       (if X <= 999
        then
          Signed_Order (Negative, Bits (X))
          = Clamp_Order ((if Negative then -X else X)))
   is
   begin
      null;
   end Bounded_Order;

   procedure Recover_Order
     (S : String; Last : Natural; Negative : Boolean; X : Wide)
   with
     Ghost,
     Pre  =>
       Last <= S'Length
       and then X in 0 .. 999
       and then Bits (X) = Run_Value (S, Exponent_Start (S, Last), S'Length)
       and then Negative_Exponent (S, Last) = Negative,
     Post => Read_Order (S, Last) = Clamp_Order ((if Negative then -X else X))
   is
   begin
      Bounded_Order (Negative, X);
   end Recover_Order;

   procedure Append_Bound (Lead : Bits; Count : Natural; C : Character)
   with
     Ghost,
     Pre  => Count < 18 and then Lead < Bound (Count) and then C in '0' .. '9',
     Post => Lead * 10 + Bits (Digit (C)) < Bound (Count + 1)
   is
   begin
      Next_Bound (Count);
   end Append_Bound;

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
          and (if (Pos - Pos'Old <= 18 - N.Count'Old
                   and then (N.Count'Old > 0
                             or else Pos = Pos'Old
                             or else S (S'First + Pos'Old) /= '0'))
               then
                 Leading = Leading'Old
                 and then N.Tail = N.Tail'Old
                 and then N.Count = N.Count'Old + (Pos - Pos'Old)
                 and then N.Lead = Run_Value (S, Pos'Old, Pos, N.Lead'Old))
          and N.Negative = N.Negative'Old
          and ((N.Count = 0)
               = (N.Count'Old = 0 and then Syntax.All_Zero (S, Pos'Old, Pos)))
      is
         Initial_Pos     : constant Natural := Pos
         with Ghost;
         Initially_Empty : constant Boolean := N.Count = 0
         with Ghost;
         Stop            : constant Natural := Syntax.After_Digits (S, Pos)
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
            pragma
              Loop_Invariant
                (if (Pos - Pos'Loop_Entry <= 18 - N.Count'Loop_Entry
                     and then (N.Count'Loop_Entry > 0
                               or else Pos = Pos'Loop_Entry
                               or else S (S'First + Pos'Loop_Entry) /= '0'))
                   then
                     Leading = Leading'Loop_Entry
                     and then N.Tail = N.Tail'Loop_Entry
                     and then N.Count
                              = N.Count'Loop_Entry + (Pos - Pos'Loop_Entry)
                     and then N.Lead
                              = Run_Value
                                  (S, Pos'Loop_Entry, Pos, N.Lead'Loop_Entry));
            if S (J) not in '0' .. '9' then
               pragma Assert (not Syntax.Digit_At (S, Pos));
               pragma Assert (Pos = Stop);
               exit;
            end if;
            pragma Assert (Pos < Stop);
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
                     Append_Bound (N.Lead, N.Count, C);
                     N.Lead := N.Lead * 10 + Bits (Digit (C));
                     N.Count := N.Count + 1;
                  else
                     N.Tail := N.Tail or C /= '0';
                  end if;
               end if;
               pragma
                 Assert
                   (Syntax.All_Zero (S, Pos'Loop_Entry, Pos + 1)
                      = (Syntax.All_Zero (S, Pos'Loop_Entry, Pos)
                         and C = '0'));
               pragma
                 Assert
                   ((N.Count = 0)
                      = (Initially_Empty
                         and then Syntax.All_Zero (S, Initial_Pos, Pos + 1)));
               Pos := Pos + 1;
               pragma Assert (if J = S'Last then Pos = Stop);
            end;
         end loop;
         pragma Assert (Pos = Stop);
         pragma
           Assert
             ((N.Count = 0)
                = (Initially_Empty
                   and then Syntax.All_Zero (S, Initial_Pos, Pos)));
      end Mantissa_Digits;
   begin
      N.Negative := S'Length > 0 and then S (S'First) = '-';
      Mantissa_Digits;
      pragma
        Assert
          (if Short_Image (S)
             then
               Pos = Start + 1
               and N.Count = 1
               and Leading = 0
               and not N.Tail
               and N.Lead = Run_Value (S, Start, Pos));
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

      pragma Assert (Pos = Syntax.Mantissa (S).Last);
      pragma Assert (if Short_Image (S) then Leading = 0 and Before = 1);
      pragma
        Assert
          (if Short_Image (S)
             then
               (declare
                  M : constant Syntax.Mantissa_Span := Syntax.Mantissa (S);
                begin
                  N.Count = 1 + (M.Last - M.Frac)
                  and not N.Tail
                  and N.Lead
                      = Run_Value
                          (S, M.Frac, M.Last, Run_Value (S, Start, M.Whole))));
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
            pragma Assert (Pos = Exponent_Start (S, Syntax.Mantissa (S).Last));
            while Syntax.Digit_At (S, Pos) loop
               pragma Loop_Invariant (Pos in Pos'Loop_Entry .. Stop);
               pragma
                 Loop_Invariant
                   (if Pos - Pos'Loop_Entry <= 3
                      then
                        Bits (Exp) = Run_Value (S, Pos'Loop_Entry, Pos)
                        and then Exp
                                 <= (case Pos - Pos'Loop_Entry is
                                       when 0      => 0,
                                       when 1      => 9,
                                       when 2      => 99,
                                       when others => 999));
               pragma Loop_Variant (Increases => Pos);
               pragma
                 Assert
                   (if Pos - Pos'Loop_Entry < 3
                      then
                        Bits (Exp * 10 + Wide (Digit (S (S'First + Pos))))
                        = Bits (Exp) * 10 + Digit_Value (S (S'First + Pos)));
               Exp :=
                 Wide'Min (Limit, Exp * 10 + Wide (Digit (S (S'First + Pos))));
               Pos := Pos + 1;
            end loop;
            if Pos /= S'Length then
               return (others => <>);
            end if;
            pragma
              Assert
                (if Short_Image (S)
                   then
                     Bits (Exp)
                     = Run_Value
                         (S,
                          Exponent_Start (S, Syntax.Mantissa (S).Last),
                          S'Length));
         end;
      end if;
      pragma
        Assert
          (if Short_Image (S)
             then
               Bits (Exp)
               = Run_Value
                   (S,
                    Exponent_Start (S, Syntax.Mantissa (S).Last),
                    S'Length));
      pragma
        Assert
          (if Short_Image (S)
             then
               Exp_Negative
               = (S'Length - Syntax.Mantissa (S).Last >= 2
                  and then S (S'First + (Syntax.Mantissa (S).Last + 1))
                           = '-'));
      N.Valid := True;
      declare
         Order : constant Wide :=
           Wide (Before)
           - Wide (Leading)
           - 1
           + (if Exp_Negative then -Exp else Exp);
      begin
         N.Order := Clamp_Order (Order);
      end;
      Bounded_Order (Exp_Negative, Exp);
      pragma Assert (if Short_Image (S) then Exp <= 999);
      pragma
        Assert
          (if Short_Image (S)
             then N.Order = Read_Order (S, Syntax.Mantissa (S).Last));
      pragma Assert (if Short_Image (S) then Read_Short (S, N));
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
         pragma
           Loop_Invariant
             (Word_Length (Value) = D'Last - J + Word_Length (V, J));
         pragma Loop_Invariant (V = Drop_Digits (Value, D'Last - J));
         pragma
           Loop_Invariant
             (if Value < 10**18 then J >= 3 and then V < Bound (J - 2));
         pragma
           Loop_Invariant
             (if Value < 1_000 then J >= 18 and then V < Bound (J - 17));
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
         if Value < 10**18 and J > 3 then
            Next_Bound (J - 3);
         end if;
         if Value < 1_000 and J > 18 then
            Next_Bound (J - 18);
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
       and then Has_Fields (Assemble'Result, Negative, D, Exp, Exp_Negative)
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
   --  Recover a consecutive group of digits of V. Remaining is the
   --  number of less significant digits after this group. Initial already
   --  contains the more significant digits before it.
   procedure Read_Places
     (S           : String;
      First, Stop : Natural;
      V           : Bits;
      Remaining   : Natural;
      Initial     : Bits)
   with
     Ghost,
     Pre  =>
       First <= Stop
       and then Stop <= S'Length
       and then Stop - First <= 20
       and then Remaining <= 20
       and then Initial = Drop_Digits (V, Remaining + (Stop - First))
       and then (for all J in First .. Stop - 1 =>
                   S (S'First + J)
                   = Last_Digit (Drop_Digits (V, Remaining + (Stop - 1 - J)))),
     Post => Run_Value (S, First, Stop, Initial) = Drop_Digits (V, Remaining)
   is
   begin
      for J in First .. Stop - 1 loop
         pragma
           Loop_Invariant
             (Run_Value (S, First, J, Initial)
                = Drop_Digits (V, Remaining + (Stop - J)));
         declare
            Places : constant Natural := Remaining + (Stop - 1 - J);
            X      : constant Bits := Drop_Digits (V, Places);
         begin
            pragma Assert (Drop_Digits (V, Places + 1) = X / 10);
            pragma Assert ((X / 10) * 10 + X mod 10 = X);
         end;
      end loop;
   end Read_Places;

   procedure Recover_Image
     (Negative : Boolean; C : Bits; K : Integer; S : String)
   is
      D         : constant String := Decimal_Digits (C);
      E         : constant Integer := K + (D'Length - 1);
      V         : constant Bits := Bits (abs E);
      Exp       : constant String :=
        (if E = 0 then "" else Decimal_Digits (V));
      Sign      : constant Natural := Boolean'Pos (Negative);
      Last      : constant Natural :=
        Sign + D'Length + Boolean'Pos (D'Length > 1);
      First_Exp : constant Natural :=
        Last + Boolean'Pos (E /= 0) + Boolean'Pos (E < 0);
      Frac      : constant Natural := Sign + 1 + Boolean'Pos (D'Length > 1);
   begin
      pragma Assert (Adjusted_Exponent (K, D'Length) = Wide (E));
      pragma Assert (Has_Fields (S, Negative, D, Exp, E < 0));
      if E /= 0 then
         for J in First_Exp .. S'Length - 1 loop
            pragma
              Assert (S (S'First + J) = Exp (Exp'First + (J - First_Exp)));
            pragma
              Assert
                (Exp (Exp'First + (J - First_Exp))
                   = Last_Digit (Drop_Digits (V, S'Length - 1 - J)));
            pragma
              Loop_Invariant
                (for all L in First_Exp .. J =>
                   S (S'First + L)
                   = Last_Digit (Drop_Digits (V, S'Length - 1 - L)));
         end loop;
         Read_Places (S, First_Exp, S'Length, V, 0, 0);
      end if;
      pragma Assert (Short_Image (S));
      Read_Places (S, Sign, Sign + 1, C, D'Length - 1, 0);
      for J in Frac .. Last - 1 loop
         pragma Assert (S (S'First + J) = D (D'First + (J - Frac + 1)));
         pragma
           Assert
             (D (D'First + (J - Frac + 1))
                = Last_Digit (Drop_Digits (C, Last - 1 - J)));
         pragma
           Loop_Invariant
             (for all L in Frac .. J =>
                S (S'First + L) = Last_Digit (Drop_Digits (C, Last - 1 - L)));
      end loop;
      Read_Places (S, Frac, Last, C, 0, Run_Value (S, Sign, Sign + 1));
      pragma Assert (Exponent_Start (S, Last) = First_Exp);
      pragma Assert (Run_Value (S, First_Exp, S'Length) = V);
      pragma
        Assert
          ((S'Length - Last >= 2 and then S (S'First + (Last + 1)) = '-')
             = (E < 0));
      pragma Assert (Bits (Wide (abs E)) = V);
      pragma Assert (Negative_Exponent (S, Last) = (E < 0));
      Recover_Order (S, Last, E < 0, Wide (abs E));
      pragma
        Assert
          (Clamp_Order ((if E < 0 then -Wide (abs E) else Wide (abs E))) = E);
   end Recover_Image;
end Float_Text.Strings;
