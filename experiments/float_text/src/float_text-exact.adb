package body Float_Text.Exact
  with SPARK_Mode
is
   Fives : constant array (Precision) of Valid_Big_Integer :=
     [5 * 5**149, 5 * 5**1074];

   function Decode (P : Precision; Mag : Bits) return Cell is
      Field    : constant Natural := Natural (Mag / Hidden (P));
      Fraction : constant Bits := Mag mod Hidden (P);
      M        : constant Bits :=
        (if Field = 0 then Fraction else Hidden (P) + Fraction);
      Scale : constant Valid_Big_Integer := 2**(Natural'Max (1, Field) - 1);
      Radius : constant Valid_Big_Integer := Fives (P) * Scale;
   begin
      pragma Assert (Fives (P) >= 2);
      pragma Assert (Scale >= 1);
      return (Words.To_Big_Integer (M) * 2 * Radius, Radius);
   end Decode;

   function Upper (P : Precision; Mag : Bits) return Valid_Big_Integer is
      C : constant Cell := Decode (P, Mag);
   begin
      return C.Center + C.Radius;
   end Upper;

   function Round
     (P : Precision; Floor : Valid_Big_Integer; Sticky : Boolean) return Bits
   is
      L : Bits := 0;
      H : Bits := Infinity (P);
   begin
      while L < H loop
         pragma Loop_Invariant (L <= H and H <= Infinity (P));
         pragma Loop_Invariant (L = 0 or else Above (P, L - 1, Floor, Sticky));
         pragma
           Loop_Invariant
             (H = Infinity (P) or else not Above (P, H, Floor, Sticky));
         pragma Loop_Variant (Decreases => H - L);
         declare
            Mid : constant Bits := L + (H - L) / 2;
         begin
            if Above (P, Mid, Floor, Sticky) then
               L := Mid + 1;
            else
               H := Mid;
            end if;
         end;
      end loop;
      return L;
   end Round;

   function Bounds (P : Precision; Mag : Bits) return Interval is
      C            : constant Cell := Decode (P, Mag);
      Lower_Radius : constant Valid_Big_Integer :=
        (if Mag > Hidden (P) and then Mag mod Hidden (P) = 0
         then C.Radius / 2
         else C.Radius);
      Open_End     : constant Valid_Big_Integer :=
        (if Mag mod 2 = 0 then 0 else 1);
   begin
      return
        (C.Center - Lower_Radius + Open_End,
         C.Center,
         C.Center + C.Radius - Open_End);
   end Bounds;

   function Best
     (I : Interval; Unit : Valid_Big_Integer) return Valid_Big_Integer
   is
      N : constant Candidates := Neighbours (I, Unit);
      L : constant Valid_Big_Integer := N.Down * Unit;
      H : constant Valid_Big_Integer := N.Up * Unit;
   begin
      if not Inside (I, L)
        or else (Inside (I, H)
                 and then (H - I.Value < I.Value - L
                           or else (H - I.Value = I.Value - L
                                    and then N.Down mod 2 = 1)))
      then
         return N.Up;
      else
         return N.Down;
      end if;
   end Best;

   function Shortest (P : Precision; Mag : Bits) return Decimal is
      I : constant Interval := Bounds (P, Mag);
      L : Grid_Exponent := -Places (P);
      H : Integer range -1075 .. 310 := 310;
   begin
      pragma Assert (Step (P, L) = 1);
      pragma Assert (Neighbours (I, 1).Down = I.Value);
      while H - L > 1 loop
         pragma Loop_Invariant (L >= -Places (P) and then L < H);
         pragma Loop_Invariant (Fits (I, Step (P, L)));
         pragma Loop_Invariant (H = 310 or else not Fits (I, Step (P, H)));
         pragma Loop_Variant (Decreases => H - L);
         declare
            Mid : constant Grid_Exponent := L + (H - L) / 2;
         begin
            if Fits (I, Step (P, Mid)) then
               L := Mid;
            else
               H := Mid;
            end if;
         end;
      end loop;
      return (Best (I, Step (P, L)), L);
   end Shortest;
end Float_Text.Exact;
