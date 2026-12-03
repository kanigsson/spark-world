--  Adapted from the portable yy to_decimal in zmij.h at e7cb9e19.
--  Copyright (c) 2025 Victor Zverovich. See comparison/LICENSE-Zmij.
with Float_Text.Exact;
with Float_Text.Exponents; use Float_Text.Exponents;
with Float_Text.Powers;
with Float_Text.Strings;

package body Float_Text.Zmij
  with SPARK_Mode
is
   use Interfaces;
   subtype Wide is Unsigned_128;
   function Hi (X : Wide) return Bits
   is (Bits (Shift_Right (X, 64)));
   function Lo (X : Wide) return Bits
   is (Bits (X and Wide (Bits'Last)));

   --  Upper 128 bits of the exact 192-bit product, specified limb by limb.
   function Multiply (H, L, Y : Bits) return Wide
   is (Wide (H) * Wide (Y) + Wide (Hi (Wide (L) * Wide (Y))))
   with
     Post =>
       (declare
          Top       : constant Wide := Wide (H) * Wide (Y);
          Delta_Low : constant Bits := Hi (Wide (L) * Wide (Y));
        begin
          Lo (Multiply'Result) = Lo (Top) + Delta_Low
          and then Hi (Multiply'Result)
                   = Hi (Top)
                     + Boolean'Pos (Lo (Top) > Bits'Last - Delta_Low)),
     Inline;

   function Format (P : Precision; Raw : Bits) return String is
      Negative : constant Boolean := Raw >= Sign_Bit (P);
      Mag      : constant Bits :=
        (if Negative then Raw - Sign_Bit (P) else Raw);
      Sig      : constant Bits := Exact.Mantissa (P, Mag);
      E        : constant Binary_Exponent :=
        Integer'Max (1, Exact.Field_Of (P, Mag))
        - Bias (P)
        - Exact.Fraction_Bits (P);
   begin
      if Mag = 0 then
         return (if Negative then "-0" else "0");
      end if;
      declare
         Irregular   : constant Boolean := Sig = Exact.Hidden (P);
         K           : constant Integer := YY_Exponent (E, Irregular);
         S           : constant Natural := YY_Shift (E, K);
         Power       : constant Wide := Powers.Scaled_Floor (-K);
         H           : constant Bits := Hi (Power);
         L           : constant Bits := Lo (Power);
         Y           : constant Bits := Shift_Left (Sig, S + 1);
         pragma Assert (Shift_Right (Y, S + 1) = Sig);
         Product     : constant Wide := Multiply (H, L, Y);
         Integral    : constant Bits := Hi (Product);
         Fraction    : constant Bits := Lo (Product);
         One         : constant Bits := Integral mod 10;
         Ten         : constant Bits := Integral - One;
         C           : constant Bits :=
           Shift_Left (One, 60) or Shift_Right (Fraction, 4);
         Half_Ulp    : constant Bits := Shift_Right (H, 4 - S);
         Even        : constant Boolean := Sig mod 2 = 0;
         Carry       : constant Bits := C + Half_Ulp;
         Boundary    : constant Bits := Shift_Left (Bits'(10), 60);
         Trim_Up     : constant Boolean :=
           (if Carry + 1 = Boundary or (K = 0 and Carry = Boundary)
            then Even
            else Carry >= Boundary);
         Trim_Down   : constant Boolean :=
           (if Irregular
            then Half_Ulp / 2 >= C
            elsif Half_Ulp = C
            then Even
            else C < Half_Ulp);
         Round_Up    : constant Boolean :=
           (if Irregular
            then Fraction > 2**63 or Half_Ulp / 2 < Shift_Right (Fraction, 4)
            elsif Fraction = 2**63
            then Integral mod 2 = 1
            else Fraction > 2**63);
         Coefficient : constant Bits :=
           (if Trim_Down or Trim_Up
            then Ten + (if Trim_Up then 10 else 0)
            else Integral + Boolean'Pos (Round_Up));
         Text        : constant String := Strings.Decimal_Digits (Coefficient);
         Last        : Positive := Text'Last;
      begin
         while Last > Text'First and then Text (Last) = '0' loop
            pragma Loop_Invariant (Last in Text'Range);
            pragma Loop_Variant (Decreases => Last);
            Last := Last - 1;
         end loop;
         return
           Strings.Scientific
             (Negative, Text (Text'First .. Last), K + (Text'Last - Last));
      end;
   end Format;
end Float_Text.Zmij;
