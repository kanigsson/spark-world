with Ada.Numerics.Big_Numbers.Big_Integers;

--  All coordinates in a format share the unit 10**(-Places). Every finite
--  value and every midpoint (including the overflow threshold) is integral.

package Float_Text.Exact
  with SPARK_Mode, Always_Terminates
is
   package Big renames Ada.Numerics.Big_Numbers.Big_Integers;
   use Big;
   package Words is new Unsigned_Conversions (Bits);

   function Places (P : Precision) return Positive
   is (if P = Binary32 then 150 else 1075);
   function Fraction_Bits (P : Precision) return Positive
   is (if P = Binary32 then 23 else 52);
   function Hidden (P : Precision) return Bits
   is (if P = Binary32 then 2**23 else 2**52);

   type Cell is record
      Center, Radius : Valid_Big_Integer;
   end record;

   function Decode (P : Precision; Mag : Bits) return Cell
   with Pre => Mag < Infinity (P), Post => Decode'Result.Radius >= 2;
   function Upper (P : Precision; Mag : Bits) return Valid_Big_Integer
   with Pre => Mag < Infinity (P);
   --  A sticky tail denotes any strictly positive remainder less than one
   --  coordinate unit. At an exact midpoint the even binary code wins.
   function Above
     (P : Precision; Mag : Bits; Floor : Valid_Big_Integer; Sticky : Boolean)
      return Boolean
   is (Floor > Upper (P, Mag)
       or else (Floor = Upper (P, Mag) and then (Sticky or Mag mod 2 = 1)))
   with Pre => Mag < Infinity (P);

   function Rounded
     (P : Precision; Floor : Valid_Big_Integer; Sticky : Boolean; Mag : Bits)
      return Boolean
   is (Mag <= Infinity (P)
       and then (Mag = 0 or else Above (P, Mag - 1, Floor, Sticky))
       and then (Mag = Infinity (P)
                 or else not Above (P, Mag, Floor, Sticky)));

   function Round
     (P : Precision; Floor : Valid_Big_Integer; Sticky : Boolean) return Bits
   with Pre => Floor >= 0, Post => Rounded (P, Floor, Sticky, Round'Result);

   subtype Grid_Exponent is Integer range -1075 .. 309;
   function Step (P : Precision; K : Grid_Exponent) return Valid_Big_Integer
   is (if K = -Places (P) then 1 else 10**(Places (P) + K))
   with Pre => K >= -Places (P), Post => Step'Result > 0;

   type Interval is record
      Low, Value, High : Valid_Big_Integer;
   end record;
   --  Closed integer interval. Move open tie endpoints inward by one unit.
   function Bounds (P : Precision; Mag : Bits) return Interval
   with
     Pre  => Mag in 1 .. Infinity (P) - 1,
     Post =>
       Bounds'Result.Low <= Bounds'Result.Value
       and Bounds'Result.Value <= Bounds'Result.High;

   type Candidates is record
      Down, Up : Valid_Big_Integer;
   end record;
   function Neighbours
     (I : Interval; Unit : Valid_Big_Integer) return Candidates
   is ((I.Value / Unit, I.Value / Unit + 1))
   with Pre => Unit > 0;
   function Inside (I : Interval; Point : Valid_Big_Integer) return Boolean
   is (Point >= I.Low and then Point <= I.High);
   function Fits (I : Interval; Unit : Valid_Big_Integer) return Boolean
   is (Inside (I, Neighbours (I, Unit).Down * Unit)
       or else Inside (I, Neighbours (I, Unit).Up * Unit))
   with Pre => Unit > 0;
   function Best
     (I : Interval; Unit : Valid_Big_Integer) return Valid_Big_Integer
   with
     Pre  => Unit > 0 and then Fits (I, Unit),
     Post => Best'Result * Unit >= I.Low and then Best'Result * Unit <= I.High;

   type Decimal is record
      Coefficient : Valid_Big_Integer;
      Exponent    : Grid_Exponent;
   end record;
   function Is_Shortest
     (I : Interval; P : Precision; D : Decimal) return Boolean
   is (D.Exponent >= -Places (P)
       and then Fits (I, Step (P, D.Exponent))
       and then D.Coefficient = Best (I, Step (P, D.Exponent))
       and then (D.Exponent = Grid_Exponent'Last
                 or else not Fits (I, Step (P, D.Exponent + 1))));

   function Shortest (P : Precision; Mag : Bits) return Decimal
   with
     Pre  => Mag in 1 .. Infinity (P) - 1,
     Post => Is_Shortest (Bounds (P, Mag), P, Shortest'Result);
end Float_Text.Exact;
