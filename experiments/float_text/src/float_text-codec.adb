with Float_Text.Exact;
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
   function Locate
     (X : Bits; Power : Entry_Value; Shift : Positive) return Position
   with Pre => X in 1 .. 2**56 and Shift in 62 .. 66
   is
      Lo    : constant Product := Product (X) * Power.M;
      Lower : constant Product := Interfaces.Shift_Right (Lo, Shift);
      Last  : constant Product := Lo + Product (X) - 1;
   begin
      if Power.Integral then
         return
           (Bits (Lower), Interfaces.Shift_Left (Lower, Shift) = Lo, True);
      else
         return
           (Bits (Lower), False, Lower = Interfaces.Shift_Right (Last, Shift));
      end if;
   end Locate;

   function Choose
     (Low, High : Bits; Twice : Position; K : Integer; Negative : Boolean)
      return String
   with Pre => Low in 1 .. High and High <= 10**18 and K in -325 .. 291
   is
      L        : Bits := Low;
      H        : Bits := High;
      T        : Bits := Twice.Floor;
      Integral : Boolean := Twice.Exact;
      E        : Integer range -325 .. 309 := K;
   begin
      --  A coarser grid is feasible iff its rounded-in endpoints overlap.
      for J in 1 .. 18 loop
         pragma Loop_Invariant (L in 1 .. H and H <= High);
         pragma Loop_Invariant (E = K + J - 1);
         exit when (L + 9) / 10 > H / 10;
         L := (L + 9) / 10;
         H := H / 10;
         Integral := Integral and T mod 10 = 0;
         T := T / 10;
         E := E + 1;
      end loop;
      declare
         C       : constant Bits := T / 2;
         Up      : constant Boolean :=
           T mod 2 = 1 and then (not Integral or C mod 2 = 1);
         Rounded : constant Bits :=
           Bits'Max (L, Bits'Min (H, C + Boolean'Pos (Up)));
         Img     : constant String := Bits'Image (Rounded);
      begin
         return Strings.Scientific (Negative, Img (2 .. Img'Last), E);
      end;
   end Choose;

   function Format (P : Precision; Raw : Bits) return String is
      Negative : constant Boolean := Raw >= Sign_Bit (P);
      Mag      : constant Bits :=
        (if Negative then Raw - Sign_Bit (P) else Raw);
      Field    : constant Natural := Natural (Mag / Exact.Hidden (P));
      E        : constant Integer :=
        Integer'Max (1, Field) - Bias (P) - Exact.Fraction_Bits (P);
      M        : constant Bits :=
        Mag mod Exact.Hidden (P) + (if Field = 0 then 0 else Exact.Hidden (P));
      K        : constant Integer := Grid (E);
      Power    : constant Entry_Value := Table (-K);
      Shift    : constant Integer := 2 - E - Power.Shift;
   begin
      if Mag = 0 then
         return (if Negative then "-0" else "0");
      end if;
      if Shift in 62 .. 66 then
         declare
            A : constant Position :=
              Locate
                (4 * M - (if Field > 1 and M = Exact.Hidden (P) then 1 else 2),
                 Power,
                 Shift);
            B : constant Position := Locate (4 * M + 2, Power, Shift);
            T : constant Position := Locate (8 * M, Power, Shift);
            L : constant Bits :=
              A.Floor + Boolean'Pos (not A.Exact or Mag mod 2 = 1);
            H : constant Bits :=
              B.Floor - Boolean'Pos (B.Exact and Mag mod 2 = 1);
         begin
            if A.Known and B.Known and T.Known and L in 1 .. H and H <= 10**18
            then
               return Choose (L, H, T, K, Negative);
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
      return L;
   end Highest_Bit;

   --  Round an endpoint X * 2**E to the target's normal or subnormal grid.
   function Pack (P : Precision; X : Product; E : Integer) return Bits
   with
     Pre  => X in 2**66 .. 2**127 - 1 and E in -1200 .. 1100,
     Post => Pack'Result <= Infinity (P)
   is
      Top    : constant Integer := Highest_Bit (X) + E;
      Binade : constant Integer := Integer'Max (1 - Bias (P), Top);
      Drop   : constant Integer := Binade - Exact.Fraction_Bits (P) - E;
   begin
      if Top > Bias (P) then
         return Infinity (P);
      elsif Drop >= 128 then
         return 0;
      else
         pragma Assert (Drop > 0);
         declare
            Q        : constant Product := Interfaces.Shift_Right (X, Drop);
            Half     : constant Product := Interfaces.Shift_Left (1, Drop - 1);
            Remain   : constant Product := X - Interfaces.Shift_Left (Q, Drop);
            Mantissa : constant Bits :=
              Bits (Q)
              + Boolean'Pos
                  (Remain > Half or else (Remain = Half and then Q mod 2 = 1));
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
         Power : constant Entry_Value := Table (N.Order - (N.Count - 1));
         Lo    : constant Product := Product (N.Lead) * Power.M;
         Hi    : constant Product :=
           (Product (N.Lead) + Boolean'Pos (N.Tail))
           * (Power.M + Boolean'Pos (not Power.Integral));
         L     : constant Bits := Pack (P, Lo, Power.Shift);
         H     : constant Bits := Pack (P, Hi, Power.Shift);
      begin
         if L = H then
            return Strings.Signed_Result (P, N.Negative, L);
         end if;
         --  At a straddled midpoint consult all input digits.
         return Reference.Parse (P, Text);
      end;
   end Parse;
end Float_Text.Codec;
