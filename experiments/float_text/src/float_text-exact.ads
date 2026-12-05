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

   function Field_Of (P : Precision; Mag : Bits) return Natural
   is (if P = Binary32 then Natural (Mag / 2**23) else Natural (Mag / 2**52))
   with Pre => Mag < Infinity (P), Post => Field_Of'Result <= 2046;
   function Mantissa (P : Precision; Mag : Bits) return Bits
   is (Mag mod Hidden (P) + (if Mag < Hidden (P) then 0 else Hidden (P)))
   with
     Pre  => Mag < Infinity (P),
     Post =>
       Mantissa'Result < 2 * Hidden (P)
       and (if Mag > 0 then Mantissa'Result > 0);
   function Scale_Of (F : Natural) return Valid_Big_Integer
   is (2**(Natural'Max (1, F) - 1));
   Fives : constant array (Precision) of Valid_Big_Integer :=
     [5 * 5**149, 5 * 5**1074];

   --  Coordinates need at most 1384 decimal digits for binary64. This
   --  loose bound also covers a rounding endpoint and the reference scratch.
   Capacity : constant := 1800;
   function Ceiling return Valid_Big_Integer
   is (10**Capacity);

   type Cell is record
      Center, Radius : Valid_Big_Integer;
   end record;

   function Decode (P : Precision; Mag : Bits) return Cell
   with
     Pre  => Mag < Infinity (P),
     Post =>
       Decode'Result.Radius >= 2
       and Decode'Result.Center >= 0
       and Decode'Result.Center + Decode'Result.Radius < Ceiling
       and Decode'Result.Radius = Fives (P) * Scale_Of (Field_Of (P, Mag))
       and Decode'Result.Center
           = Words.To_Big_Integer (Mantissa (P, Mag))
             * 2
             * Decode'Result.Radius;
   function Upper (P : Precision; Mag : Bits) return Valid_Big_Integer
   with
     Pre  => Mag < Infinity (P),
     Post => Upper'Result = Decode (P, Mag).Center + Decode (P, Mag).Radius;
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

   --  Test the two cells beside a predicted midpoint before searching.
   --  The result satisfies Rounded for every finite or infinite prediction.
   function Round_Near
     (P : Precision; Floor : Valid_Big_Integer; Sticky : Boolean; Hint : Bits)
      return Bits
   with
     Pre  => Floor >= 0 and Hint <= Infinity (P),
     Post => Rounded (P, Floor, Sticky, Round_Near'Result);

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
       and Bounds'Result.Value <= Bounds'Result.High
       and Bounds'Result.Value >= 0
       and Bounds'Result.High < Ceiling
       and Bounds'Result.Low
           = Upper (P, Mag - 1) + Words.To_Big_Integer (Mag mod 2)
       and Bounds'Result.High
           = Upper (P, Mag) - Words.To_Big_Integer (Mag mod 2);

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
   function Preferred
     (I : Interval; Unit, Candidate, Other : Valid_Big_Integer) return Boolean
   is (not Inside (I, Other * Unit)
       or else Candidate = Other
       or else abs (Candidate * Unit - I.Value) < abs (Other * Unit - I.Value)
       or else (abs (Candidate * Unit - I.Value) = abs (Other * Unit - I.Value)
                and then Candidate mod 2 = 0));
   function Best
     (I : Interval; Unit : Valid_Big_Integer) return Valid_Big_Integer
   with
     Pre  => Unit > 0 and then Fits (I, Unit),
     Post =>
       Inside (I, Best'Result * Unit)
       and then (Best'Result = Neighbours (I, Unit).Down
                 or Best'Result = Neighbours (I, Unit).Up)
       and then Preferred (I, Unit, Best'Result, Neighbours (I, Unit).Down)
       and then Preferred (I, Unit, Best'Result, Neighbours (I, Unit).Up);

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
     Post =>
       Is_Shortest (Bounds (P, Mag), P, Shortest'Result)
       and then Shortest'Result.Coefficient >= 0
       and then Shortest'Result.Coefficient < Ceiling
       and then Rounded
                  (P,
                   Shortest'Result.Coefficient
                   * Step (P, Shortest'Result.Exponent),
                   False,
                   Mag);
   --  Any witness in this rounding cell is sent back to the same encoding.
   --  Applying this to Shortest's postcondition gives the numerical round trip.
   procedure Recover
     (P : Precision; Floor : Valid_Big_Integer; Sticky : Boolean; Mag : Bits)
   with
     Ghost,
     Pre  => Floor >= 0 and then Rounded (P, Floor, Sticky, Mag),
     Post => Round (P, Floor, Sticky) = Mag;
end Float_Text.Exact;
