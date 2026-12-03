with Float_Text.Exact;
with Float_Text.Grids;
with Float_Text.Strings;
with Float_Text.Powers;
with Float_Text.Reference;

package body Float_Text.Codec
  with SPARK_Mode
is
   use Powers;
   use type Product;
   function Bias (P : Precision) return Positive
   is (if P = Binary32 then 127 else 1023);

   --  Ada integer division truncates toward zero.
   function Grid (E : Integer) return Integer
   is ((E * 78_913 - (if E < 0 then 262_143 else 0)) / 262_144 - 1)
   with Pre => E in -1074 .. 971, Post => Grid'Result in -325 .. 291;

   type Position is record
      Floor        : Bits;
      Exact, Known : Boolean;
   end record;
   type Enclosure is record
      Low, High : Product;
      Integral  : Boolean;
   end record;

   --  Inclusive bounds on floor(X * 10**q / 2**Power.Shift). The cache
   --  supplies 67 leading bits and 64 further bits. For an inexact cache
   --  entry the upper rational endpoint is open, hence the subtraction of 1.
   procedure Carry (A, B : Product)
   with
     Ghost,
     Pre  => A <= B and B - A < 2**64,
     Post =>
       Interfaces.Shift_Right (B, 64) <= Interfaces.Shift_Right (A, 64) + 1
   is
   begin
      pragma Assert (Interfaces.Shift_Right (A, 64) = A / 2**64);
      pragma Assert (Interfaces.Shift_Right (B, 64) = B / 2**64);
   end Carry;
   procedure Add_Carry (Main, Low, High : Product)
   with
     Ghost,
     Pre  =>
       Main <= 2**123 and Low <= High and High <= 2**64 and High <= Low + 1,
     Post => Main + Low <= Main + High and Main + High <= Main + Low + 1
   is
   begin
      null;
   end Add_Carry;
   function Multiply (X : Bits; Power : Entry_Value) return Enclosure
   with
     Pre  => X in 1 .. 2**56,
     Post =>
       (Multiply'Result.Low <= Multiply'Result.High
        and Multiply'Result.High <= Multiply'Result.Low + 1
        and Multiply'Result.High < 2**123)
       and then (declare
                   Primary  : constant Product := Product (X) * Power.M;
                   Fraction : constant Product :=
                     Product (X) * Product (Power.Tail);
                   Width    : constant Product :=
                     (if Power.Tail_Exact then 0 else Product (X) - 1);
                 begin
                   Multiply'Result.Low = Primary + Fraction / 2**64
                   and Multiply'Result.High
                       = Primary + (Fraction + Width) / 2**64
                   and Multiply'Result.Integral
                       = (Power.Tail_Exact and Fraction mod 2**64 = 0))
   is
      Main  : constant Product := Product (X) * Power.M;
      Extra : constant Product := Product (X) * Product (Power.Tail);
      Last  : constant Product :=
        (if Power.Tail_Exact then Extra else Extra + Product (X) - 1);
   begin
      Carry (Extra, Last);
      Add_Carry
        (Main,
         Interfaces.Shift_Right (Extra, 64),
         Interfaces.Shift_Right (Last, 64));
      return
        (Main + Interfaces.Shift_Right (Extra, 64),
         Main + Interfaces.Shift_Right (Last, 64),
         Power.Tail_Exact and Extra mod 2**64 = 0);
   end Multiply;

   function Locate (E : Enclosure; Shift : Positive) return Position
   with
     Pre  => E.Low <= E.High and E.High < 2**123 and Shift in 62 .. 66,
     Post =>
       Locate'Result.Floor < 2**61
       and then (if Locate'Result.Known
                 then
                   Interfaces.Shift_Left (Product (Locate'Result.Floor), Shift)
                   <= E.Low
                   and E.High
                       < Interfaces.Shift_Left
                           (Product (Locate'Result.Floor) + 1, Shift)
                   and Locate'Result.Exact
                       = (E.Integral
                          and Interfaces.Shift_Left
                                (Product (Locate'Result.Floor), Shift)
                              = E.Low))
   is
      Q : constant Product := Interfaces.Shift_Right (E.Low, Shift);
   begin
      return
        (Bits (Q),
         E.Integral and Interfaces.Shift_Left (Q, Shift) = E.Low,
         Q = Interfaces.Shift_Right (E.High, Shift));
   end Locate;

   function Decimal_Digits (Value : Bits) return String
   with
     Post =>
       Decimal_Digits'Result'Length in 1 .. 20
       and then Decimal_Digits'Result (Decimal_Digits'Result'First)
                in '0' .. '9'
   is
      D : String (1 .. 20) := [others => '0'];
      V : Bits := Value;
   begin
      for J in reverse D'Range loop
         pragma Loop_Invariant (V <= Value);
         D (J) := Character'Val (Character'Pos ('0') + Natural (V mod 10));
         V := V / 10;
         if V = 0 then
            return D (J .. D'Last);
         end if;
      end loop;
      return D;
   end Decimal_Digits;

   function Format (P : Precision; Raw : Bits) return String is
      Negative : constant Boolean := Raw >= Sign_Bit (P);
      Mag      : constant Bits :=
        (if Negative then Raw - Sign_Bit (P) else Raw);
      Field    : constant Natural := Exact.Field_Of (P, Mag);
      E        : constant Integer :=
        Integer'Max (1, Field) - Bias (P) - Exact.Fraction_Bits (P);
      M        : constant Bits := Exact.Mantissa (P, Mag);
      K        : constant Integer := Grid (E);
      Power    : constant Entry_Value := Lookup (-K);
      Shift    : constant Integer := 2 - E - Power.Shift;
   begin
      if Mag = 0 then
         return (if Negative then "-0" else "0");
      end if;
      pragma Assert (M in 1 .. 2 * Exact.Hidden (P) - 1);
      if Shift in 62 .. 66 then
         declare
            A : constant Position :=
              Locate
                (Multiply
                   (4
                    * M
                    - (if Field > 1 and M = Exact.Hidden (P) then 1 else 2),
                    Power),
                 Shift);
            B : constant Position :=
              Locate (Multiply (4 * M + 2, Power), Shift);
            T : constant Position := Locate (Multiply (8 * M, Power), Shift);
            L : constant Bits :=
              A.Floor + Boolean'Pos (not A.Exact or Mag mod 2 = 1);
            H : constant Bits :=
              B.Floor - Boolean'Pos (B.Exact and Mag mod 2 = 1);
         begin
            if A.Known and B.Known and T.Known and L in 1 .. H and H <= 10**18
            then
               declare
                  D : constant Grids.Choice :=
                    Grids.Select_Coefficient ((L, H, T.Floor, T.Exact));
               begin
                  return
                    Strings.Scientific
                      (Negative,
                       Decimal_Digits (D.Coefficient),
                       K + D.Removed);
               end;
            end if;
         end;
      end if;
      return Reference.Format (P, Raw);
   end Format;

   subtype Bit_Index is Natural range 66 .. 126;
   function Highest_Bit (X : Product) return Bit_Index
   with
     Pre  => X in 2**66 .. 2**127 - 1,
     Post =>
       X < Interfaces.Shift_Left (1, Highest_Bit'Result + 1)
       and X >= Interfaces.Shift_Left (1, Highest_Bit'Result)
   is
      L : Bit_Index := 66;
      H : Natural range 67 .. 127 := 127;
   begin
      while H - L > 1 loop
         pragma
           Loop_Invariant
             (L < H
                and X >= Interfaces.Shift_Left (1, L)
                and X < Interfaces.Shift_Left (1, H));
         pragma Loop_Variant (Decreases => H - L);
         declare
            Mid : constant Bit_Index := L + (H - L) / 2;
         begin
            if Interfaces.Shift_Right (X, Mid) /= 0 then
               L := Mid;
            else
               H := Mid;
            end if;
         end;
      end loop;
      pragma Assert (H = L + 1);
      pragma Assert (X < Interfaces.Shift_Left (1, H));
      return L;
   end Highest_Bit;

   function Round_Mantissa (Q, Remainder, Half : Product) return Bits
   with
     Pre  =>
       Q < 2**53 and Half > 0 and Half <= 2**126 and Remainder < 2 * Half,
     Post =>
       Product (Round_Mantissa'Result) in Q .. Q + 1
       and (if Product (Round_Mantissa'Result) = Q
            then Remainder <= Half
            else Remainder >= Half)
       and (if Remainder = Half then Round_Mantissa'Result mod 2 = 0)
   is
   begin
      return
        Bits (Q)
        + Boolean'Pos
            (Remainder > Half or else (Remainder = Half and Q mod 2 = 1));
   end Round_Mantissa;

   --  Round an endpoint X * 2**E to the target's normal or subnormal grid.
   function Pack (P : Precision; X : Product; E : Integer) return Bits
   with
     Pre  => X in 2**66 .. 2**127 - 1 and E in -1200 .. 1100,
     Post => Pack'Result <= Infinity (P)
   is
      Index  : constant Bit_Index := Highest_Bit (X);
      Top    : constant Integer := Index + E;
      Binade : constant Integer := Integer'Max (1 - Bias (P), Top);
      Drop   : constant Integer := Binade - Exact.Fraction_Bits (P) - E;
   begin
      if Top > Bias (P) then
         return Infinity (P);
      elsif Drop >= 128 then
         return 0;
      else
         pragma Assert (Drop >= Index - 52);
         pragma Assert (Interfaces.Shift_Right (X, Index + 1) = 0);
         pragma
           Assert
             (Interfaces.Shift_Right (Interfaces.Shift_Right (X, Drop), 53)
                = Interfaces.Shift_Right (X, Drop + 53));
         pragma Assert (Drop + 53 >= Index + 1);
         pragma Assert (Interfaces.Shift_Right (X, Drop + 53) = 0);
         pragma Assert (Interfaces.Shift_Right (X, Drop) < 2**53);
         declare
            Q        : constant Product := Interfaces.Shift_Right (X, Drop);
            Unit     : constant Product := Interfaces.Shift_Left (1, Drop);
            Half     : constant Product := Unit / 2;
            Remain   : constant Product := X - Interfaces.Shift_Left (Q, Drop);
            pragma Assert (Unit mod 2 = 0);
            pragma Assert (Unit = 2 * Half);
            pragma Assert (Remain < Interfaces.Shift_Left (1, Drop));
            Mantissa : constant Bits := Round_Mantissa (Q, Remain, Half);
         begin
            return
              Bits'Min
                (Infinity (P),
                 Bits (Binade + Bias (P) - 1) * Exact.Hidden (P) + Mantissa);
         end;
      end if;
   end Pack;

   function Parse (P : Precision; Text : String) return Parse_Result is
      N : constant Strings.Numeral := Strings.Scan (Text);
   begin
      if not N.Valid then
         return (Status => Invalid);
      elsif N.Count = 0 or else N.Order < -324 then
         return Strings.Signed_Result (P, N.Negative, 0);
      elsif N.Order > 308 then
         return (Status => Overflow);
      end if;
      declare
         Power : constant Entry_Value := Lookup (N.Order - (N.Count - 1));
         Lo    : constant Product := Product (N.Lead) * Power.M;
         Hi    : constant Product :=
           (Product (N.Lead) + Boolean'Pos (N.Tail))
           * (Power.M + Boolean'Pos (not Power.Integral));
         pragma
           Assert (Product (N.Lead) + Boolean'Pos (N.Tail) in 1 .. 10**18);
         pragma
           Assert
             (Power.M + Boolean'Pos (not Power.Integral) in 2**66 .. 2**67);
         pragma Assert (Hi in 2**66 .. 2**127 - 1);
         L     : constant Bits := Pack (P, Lo, Power.Shift);
         H     : constant Bits := Pack (P, Hi, Power.Shift);
      begin
         if L = H then
            return Strings.Signed_Result (P, N.Negative, L);
         end if;
         --  Compare the full input with the straddled midpoint. An interval
         --  wider than one ulp uses the reference search.
         declare
            V   : constant Strings.Coordinate :=
              Strings.Coordinates (P, Text, N);
            Mag : Bits;
         begin
            if L < Infinity (P) and then H = L + 1 then
               Mag := (if Exact.Above (P, L, V.Floor, V.Sticky) then H else L);
            else
               Mag := Exact.Round (P, V.Floor, V.Sticky);
            end if;
            return Strings.Signed_Result (P, N.Negative, Mag);
         end;
      end;
   end Parse;
end Float_Text.Codec;
