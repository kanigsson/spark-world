with Float_Text.Arithmetic; use Float_Text.Arithmetic;

package body Float_Text.Exact
  with SPARK_Mode
is
   function Make_Cell (M, Scale, Five : Valid_Big_Integer) return Cell
   with
     Pre  =>
       M >= 0
       and M <= 9_007_199_254_740_992
       and Scale >= 1
       and Scale <= Big_Integer'(10)**682
       and Five >= 2
       and Five <= Big_Integer'(10)**1075,
     Post =>
       Make_Cell'Result.Radius >= 2
       and Make_Cell'Result.Center >= 0
       and Make_Cell'Result.Center + Make_Cell'Result.Radius < Ceiling
       and Make_Cell'Result.Radius = Five * Scale
       and Make_Cell'Result.Center = M * 2 * Make_Cell'Result.Radius
   is
      R : constant Valid_Big_Integer := Five * Scale;
      C : constant Valid_Big_Integer := M * 2 * R;
   begin
      Product_Bounds
        (Five, Scale, 2, Big_Integer'(10)**1075, 1, Big_Integer'(10)**682);
      Join (1075, 682);
      Product_Bounds (M * 2, R, 0, 2 * M, 0, R);
      pragma Assert (R >= 2 and C >= 0);
      pragma Assert (R <= Big_Integer'(10)**1757);
      pragma Assert (C + R = (2 * M + 1) * R);
      Join (1, 1);
      Join (2, 2);
      Join (4, 4);
      Join (8, 8);
      Join (16, 1);
      pragma Assert (Big_Integer'(10)**17 = 100_000_000_000_000_000);
      pragma Assert (2 * M + 1 <= Big_Integer'(10)**17);
      Product_Bounds
        (2 * M + 1, R, 0, Big_Integer'(10)**17, 0, Big_Integer'(10)**1757);
      Join (17, 1757);
      pragma Assert (C + R <= Big_Integer'(10)**1774);
      return (C, R);
   end Make_Cell;

   function Decode (P : Precision; Mag : Bits) return Cell is
      Field : constant Natural := Field_Of (P, Mag);
      M     : constant Bits := Mantissa (P, Mag);
      Scale : constant Valid_Big_Integer := Scale_Of (Field);
   begin
      pragma Assert (M <= 2**53);
      pragma Assert (Scale <= Big_Integer'(2)**2046);
      Octets (682);
      Power_Order (8, 10, 682);
      pragma Assert (Big_Integer'(2)**2046 <= Big_Integer'(10)**682);
      pragma Assert (Fives (P) >= 2);
      Power_Order (5, 10, Places (P));
      pragma Assert (Fives (P) = Big_Integer'(5)**Places (P));
      pragma Assert (Fives (P) <= Big_Integer'(10)**1075);
      return Make_Cell (Words.To_Big_Integer (M), Scale, Fives (P));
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

   function Round_Near
     (P : Precision; Floor : Valid_Big_Integer; Sticky : Boolean; Hint : Bits)
      return Bits is
   begin
      if Hint < Infinity (P) and then Above (P, Hint, Floor, Sticky) then
         if Hint + 1 = Infinity (P)
           or else not Above (P, Hint + 1, Floor, Sticky)
         then
            return Hint + 1;
         end if;
      elsif Hint = 0 or else Above (P, Hint - 1, Floor, Sticky) then
         return Hint;
      end if;
      return Round (P, Floor, Sticky);
   end Round_Near;

   procedure Double_Predecessor (M, Prev : Bits)
   with
     Ghost,
     Pre  => M in 1 .. 2**53 and Prev = 2 * M - 1,
     Post => Words.To_Big_Integer (Prev) + 1 = 2 * Words.To_Big_Integer (M)
   is
   begin
      null;
   end Double_Predecessor;

   procedure Double_Spacing (M, Before : Valid_Big_Integer; C, B : Cell)
   with
     Ghost,
     Pre  =>
       Before + 1 = 2 * M
       and C.Radius = 2 * B.Radius
       and C.Center = M * 2 * C.Radius
       and B.Center = Before * 2 * B.Radius,
     Post => C.Center = B.Center + 2 * B.Radius
   is
   begin
      null;
   end Double_Spacing;
   procedure Previous_Field (P : Precision; Mag : Bits)
   with
     Ghost,
     Pre  => Mag in 1 .. Infinity (P) - 1,
     Post =>
       Field_Of (P, Mag - 1)
       = Field_Of (P, Mag) - (if Mag mod Hidden (P) = 0 then 1 else 0)
       and (if Mag > Hidden (P) and Mag mod Hidden (P) = 0
            then Field_Of (P, Mag) >= 2)
   is
   begin
      if P = Binary32 then
         pragma
           Assert
             ((Mag - 1) / 2**23
                = Mag / 2**23 - (if Mag mod 2**23 = 0 then 1 else 0));
      else
         pragma
           Assert
             ((Mag - 1) / 2**52
                = Mag / 2**52 - (if Mag mod 2**52 = 0 then 1 else 0));
      end if;
   end Previous_Field;

   procedure Adjacent (P : Precision; Mag : Bits)
   with
     Ghost,
     Pre  => Mag in 1 .. Infinity (P) - 1,
     Post =>
       Upper (P, Mag - 1)
       = Decode (P, Mag).Center
         - (if Mag > Hidden (P) and Mag mod Hidden (P) = 0
            then Decode (P, Mag).Radius / 2
            else Decode (P, Mag).Radius)
   is
      F      : constant Natural := Field_Of (P, Mag);
      Prev   : constant Natural := Field_Of (P, Mag - 1);
      M      : constant Bits := Mantissa (P, Mag);
      Before : constant Bits := Mantissa (P, Mag - 1);
      C      : constant Cell := Decode (P, Mag);
      B      : constant Cell := Decode (P, Mag - 1);
   begin
      Previous_Field (P, Mag);
      if Mag > Hidden (P) and Mag mod Hidden (P) = 0 then
         pragma Assert (M = Hidden (P) and Before = 2 * Hidden (P) - 1);
         pragma Assert (Prev = F - 1 and F >= 2);
         pragma Assert (Scale_Of (F) = 2 * Scale_Of (Prev));
         pragma Assert (C.Radius = 2 * B.Radius);
         pragma Assert (Before = 2 * M - 1);
         Double_Predecessor (M, Before);
         pragma
           Assert
             (Words.To_Big_Integer (Before) + 1
                = 2 * Words.To_Big_Integer (M));
         Double_Spacing
           (Words.To_Big_Integer (M), Words.To_Big_Integer (Before), C, B);
         pragma Assert (C.Center = B.Center + 2 * B.Radius);
      else
         if Mag mod Hidden (P) = 0 then
            pragma Assert (Mag = Hidden (P));
            pragma Assert (Prev = 0 and F = 1);
         else
            pragma Assert (Prev = F);
         end if;
         pragma Assert (Prev = F or (Prev = 0 and F = 1));
         pragma Assert (C.Radius = B.Radius);
         pragma Assert (Before = M - 1);
         pragma
           Assert
             (Words.To_Big_Integer (Before) + 1 = Words.To_Big_Integer (M));
         pragma Assert (C.Center = B.Center + 2 * B.Radius);
      end if;
   end Adjacent;
   function Bounds (P : Precision; Mag : Bits) return Interval is
      C            : constant Cell := Decode (P, Mag);
      Lower_Radius : constant Valid_Big_Integer :=
        (if Mag > Hidden (P) and then Mag mod Hidden (P) = 0
         then C.Radius / 2
         else C.Radius);
      Open_End     : constant Valid_Big_Integer :=
        (if Mag mod 2 = 0 then 0 else 1);
   begin
      Adjacent (P, Mag);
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
      declare
         Unit  : constant Valid_Big_Integer := Step (P, L);
         Value : constant Valid_Big_Integer := Best (I, Unit);
      begin
         Nonnegative_Quotient (I.Value, Unit);
         pragma Assert (Neighbours (I, Unit).Down >= 0);
         pragma Assert (Value >= 0);
         pragma Assert (Value <= Value * Unit);
         pragma Assert (Inside (I, Value * Unit));
         pragma Assert ((Mag - 1) mod 2 /= Mag mod 2);
         if Mag mod 2 = 0 then
            pragma Assert (Value * Unit >= Upper (P, Mag - 1));
            pragma Assert (Value * Unit <= Upper (P, Mag));
         else
            pragma Assert (Value * Unit > Upper (P, Mag - 1));
            pragma Assert (Value * Unit < Upper (P, Mag));
         end if;
         pragma Assert (Rounded (P, Value * Unit, False, Mag));
         return (Value, L);
      end;
   end Shortest;
   procedure Increasing (P : Precision; A, B : Bits)
   with
     Ghost,
     Pre  => A < B and B < Infinity (P),
     Post => Upper (P, A) < Upper (P, B)
   is
   begin
      for K in A + 1 .. B loop
         pragma Loop_Invariant (Upper (P, A) <= Upper (P, K - 1));
         Adjacent (P, K);
         pragma Assert (Upper (P, K - 1) <= Decode (P, K).Center);
         pragma Assert (Upper (P, K - 1) < Upper (P, K));
      end loop;
   end Increasing;

   procedure Exclude
     (P : Precision; Floor : Valid_Big_Integer; Sticky : Boolean; A, B : Bits)
   with
     Ghost,
     Pre  =>
       A < B
       and then B <= Infinity (P)
       and then not Above (P, A, Floor, Sticky),
     Post => not Above (P, B - 1, Floor, Sticky)
   is
   begin
      if A < B - 1 then
         Increasing (P, A, B - 1);
      end if;
   end Exclude;

   procedure Recover
     (P : Precision; Floor : Valid_Big_Integer; Sticky : Boolean; Mag : Bits)
   is
      Actual : constant Bits := Round (P, Floor, Sticky);
   begin
      if Actual < Mag then
         Exclude (P, Floor, Sticky, Actual, Mag);
      elsif Actual > Mag then
         Exclude (P, Floor, Sticky, Mag, Actual);
      end if;
   end Recover;
end Float_Text.Exact;
