--  Adapted from Zig PR 37793 (MIT, see LICENSE-Zig).
with Float_Text.Exact;
with Float_Text.Powers;
with Float_Text.Strings;

package body Float_Text.Unrounded is
   use Interfaces;
   subtype Wide is Unsigned_128;

   --  ceil(10**q * 2**(127-floor(log2(10**q)))) = High*2**64 - Correction.
   type Power is record
      High, Correction : Bits;
   end record;
   type Table is array (Powers.Decimal_Power) of Power;
   function Build_Table return Table is
      T : Table;
   begin
      for Q in T'Range loop
         declare
            V        : constant Powers.Entry_Value := Powers.Lookup (Q);
            Fraction : constant Bits :=
              Shift_Left (Bits (V.M mod 8), 61) + Shift_Right (V.Tail, 3);
            Low      : constant Bits :=
              Fraction
              + Boolean'Pos (V.Tail mod 8 /= 0 or else not V.Tail_Exact);
            H        : constant Bits := Bits (V.M / 8);
         begin
            T (Q) :=
              (H + Boolean'Pos (V.M mod 8 /= 0 or else not V.Integral),
               0 - Low);
         end;
      end loop;
      return T;
   end Build_Table;
   Cache : constant Table := Build_Table;

   function Leading_Zeros (X : Bits) return Integer;
   pragma Import (Intrinsic, Leading_Zeros, "__builtin_clzll");

   function Floor_Div (A : Integer; B : Positive) return Integer
   is ((A - A mod B) / B);
   function Log2_Pow10 (P : Integer) return Integer
   is (Floor_Div (P * 108_853, 32_768));
   function Log10_Pow2 (E : Integer) return Integer
   is (Floor_Div (E * 78_913, 262_144));

   --  Return the integer part followed by the half and sticky bits.
   function Scale (X : Bits; C : Power; S : Natural) return Bits is
      First : constant Wide := Wide (X) * Wide (C.High);
      H     : Bits := Bits (Shift_Right (First, 64));
      Tail  : Bits := 1;
   begin
      if (H and (Shift_Left (Bits'(1), S mod 64) - 1)) = 0 then
         declare
            Middle     : constant Bits := Bits (First and Wide (Bits'Last));
            Correction : constant Bits :=
              Bits (Shift_Right (Wide (X) * Wide (C.Correction), 64));
         begin
            Tail := Boolean'Pos (Middle - Correction > 1);
            H := H - Boolean'Pos (Middle < Correction);
         end;
      end if;
      return Shift_Right (H, S) or Tail;
   end Scale;

   function Nearest (U : Bits) return Bits
   is (Shift_Right (U + 1 + (Shift_Right (U, 2) and 1), 2));
   function Bias (P : Precision) return Integer
   is (if P = Binary32 then 127 else 1023);

   --  Same digit writer as the production formatter for the Ada comparison.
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
      Mag      : constant Bits := Raw mod Sign_Bit (P);
      Frac     : constant Natural := Exact.Fraction_Bits (P);
      Field    : constant Integer := Exact.Field_Of (P, Mag);
      Mantissa : constant Bits := Exact.Mantissa (P, Mag);
   begin
      if Mag = 0 then
         return (if Negative then "-0" else "0");
      end if;
      declare
         Z            : constant Natural := Leading_Zeros (Mantissa);
         M            : constant Bits := Shift_Left (Mantissa, Z);
         Ulp_Exponent : constant Integer :=
           Integer'Max (1, Field) - Bias (P) - Frac;
         E            : constant Integer := Ulp_Exponent - Z;
         Skew         : constant Boolean :=
           Field > 1 and Mantissa = Exact.Hidden (P);
         Q            : constant Integer :=
           -(if Skew
             then Floor_Div (Ulp_Exponent * 631_305 - 261_663, 2**21)
             else Log10_Pow2 (Ulp_Exponent));
         C            : constant Power := Cache (Q);
         S            : constant Natural := -(E + Log2_Pow10 (Q) + 3);
         Half         : constant Bits := Shift_Left (Bits'(1), Z - 1);
         Odd          : constant Bits := Mantissa mod 2;
         Lo           : constant Bits :=
           Shift_Right
             (Scale (M - (if Skew then Half / 2 else Half), C, S) + Odd + 3,
              2);
         Hi           : constant Bits :=
           Shift_Right (Scale (M + Half, C, S) - Odd, 2);
         D            : Bits := Hi / 10;
         K            : Integer := -Q;
      begin
         if D * 10 >= Lo then
            K := K + 1;
            while D mod 10 = 0 loop
               D := D / 10;
               K := K + 1;
            end loop;
         elsif Lo = Hi then
            D := Lo;
         else
            D := Nearest (Scale (M, C, S));
         end if;
         return Strings.Scientific (Negative, Decimal_Digits (D), K);
      end;
   end Format;

   function Pack (P : Precision; D : Bits; Q : Integer) return Bits is
      Frac : constant Natural := Exact.Fraction_Bits (P);
      Z    : constant Natural := Leading_Zeros (D);
      L    : constant Integer := Log2_Pow10 (Q);
      E    : Integer :=
        Integer'Min (Bias (P) - 1 + Frac, Frac + 1 - (64 - Z) - L);
      S    : constant Integer := -(E - Z + L + 3);
      U, M : Bits;
   begin
      if S >= 64 then
         return 0;
      end if;
      U := Scale (Shift_Left (D, Z), Cache (Q), S);
      if U >= Shift_Left (Bits'(4), Frac + 1) - 2 then
         U := Shift_Right (U, 1) or (U and 1);
         E := E - 1;
      end if;
      M := Nearest (U);
      if M < Exact.Hidden (P) then
         return M;
      elsif Frac + Bias (P) - E >= 2 * Bias (P) + 1 then
         return Infinity (P);
      end if;
      return
        Bits (Frac + Bias (P) - E) * Exact.Hidden (P) + (M - Exact.Hidden (P));
   end Pack;

   function Parse (P : Precision; S : String) return Parse_Result is
      N   : constant Strings.Numeral := Strings.Scan (S);
      Mag : Bits;
   begin
      if not N.Valid then
         return (Status => Invalid);
      elsif N.Count = 0 or else N.Order < -324 then
         Mag := 0;
      elsif N.Order > 308 then
         Mag := Infinity (P);
      else
         declare
            Q : constant Integer := N.Order - N.Count + 1;
         begin
            Mag := Pack (P, N.Lead, Q);
            if N.Tail and then Mag /= Pack (P, N.Lead + 1, Q) then
               declare
                  V : constant Strings.Coordinate :=
                    Strings.Coordinates (P, S, N);
               begin
                  Mag := Exact.Round (P, V.Floor, V.Sticky);
               end;
            end if;
         end;
      end if;
      return Strings.Signed_Result (P, N.Negative, Mag);
   end Parse;
end Float_Text.Unrounded;
