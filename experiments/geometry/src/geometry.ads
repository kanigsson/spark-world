with Ada.Numerics.Big_Numbers.Big_Integers;

package Geometry
  with SPARK_Mode
is
   type Coordinate is range -2**31 .. 2**31 - 1;
   type Point is record
      X, Y : Coordinate;
   end record;
   function Before (Left, Right : Point) return Boolean
   is (Left.X < Right.X or else (Left.X = Right.X and then Left.Y < Right.Y));
   type Point_Array is array (Positive range <>) of Point;
   type Sign is (Negative, Zero, Positive_Sign);

   type Wide is range -2**127 .. 2**127 - 1;
   package Big renames Ada.Numerics.Big_Numbers.Big_Integers;
   use type Big.Big_Integer;
   package Conversions is new Big.Signed_Conversions (Wide);
   function Value (X : Wide) return Big.Valid_Big_Integer
   renames Conversions.To_Big_Integer;

   function Sign_Of (X : Wide) return Sign
   is (if X < 0 then Negative elsif X > 0 then Positive_Sign else Zero);

   --  Differences of two coordinates, including opposite extremes.
   subtype Displacement is Wide range 1 - 2**32 .. 2**32 - 1;
   function DX (P, Origin : Point) return Displacement
   is (Wide (P.X) - Wide (Origin.X));
   function DY (P, Origin : Point) return Displacement
   is (Wide (P.Y) - Wide (Origin.Y));

   subtype Minor is Wide range -(2**65) .. 2**65;
   function Determinant (AX, AY, BX, BY : Displacement) return Minor
   with
     Post =>
       Value (Determinant'Result)
       = Value (AX) * Value (BY) - Value (AY) * Value (BX);

   function Twice_Area (Origin, First, Second : Point) return Minor
   is (Determinant
         (DX (First, Origin),
          DY (First, Origin),
          DX (Second, Origin),
          DY (Second, Origin)));
   function Orientation (A, B, C : Point) return Sign
   is (Sign_Of (Twice_Area (A, B, C)));

   subtype Distance is Wide range 0 .. 2**65;
   --  Explicit products also give the exact mathematical square when the
   --  FSF 16.1 Big_Integer runtime executes contracts with a base of -2.
   function Squared_Distance (A, B : Point) return Distance
   with
     Post =>
       Squared_Distance'Result = DX (A, B)**2 + DY (A, B)**2
       and then Value (Squared_Distance'Result)
                = Value (DX (A, B))
                  * Value (DX (A, B))
                  + Value (DY (A, B)) * Value (DY (A, B));
   function Compare_Distances (A, B, C, D : Point) return Sign
   is (Sign_Of (Squared_Distance (A, B) - Squared_Distance (C, D)));

   type Exact_Determinant is private;
   function Value (X : Exact_Determinant) return Big.Valid_Big_Integer;
   function Model_Sign (X : Big.Valid_Big_Integer) return Sign
   is (if X < 0 then Negative elsif X > 0 then Positive_Sign else Zero)
   with Ghost;
   function Sign_Of (X : Exact_Determinant) return Sign
   with Post => Sign_Of'Result = Model_Sign (Value (X));

   --  Expand the determinant of rows (x,y,x*x+y*y,1) about D.
   function Circle_Value (A, B, C, D : Point) return Big.Valid_Big_Integer
   is (Value (Squared_Distance (A, D))
       * Value (Twice_Area (D, B, C))
       + Value (Squared_Distance (B, D)) * Value (Twice_Area (D, C, A))
       + Value (Squared_Distance (C, D)) * Value (Twice_Area (D, A, B)))
   with Ghost;
   function Circle_Determinant (A, B, C, D : Point) return Exact_Determinant
   with Post => Value (Circle_Determinant'Result) = Circle_Value (A, B, C, D);

   --  Positive inside a counterclockwise defining triple, negative inside
   --  a clockwise one. For a collinear triple the determinant still exists.
   function In_Circle (A, B, C, D : Point) return Sign
   with Post => In_Circle'Result = Model_Sign (Circle_Value (A, B, C, D));

private
   Radix : constant := 2**60;
   type Exact_Determinant is record
      High : Wide;
      Low  : Wide range 0 .. Radix - 1;
   end record;
   function Value (X : Exact_Determinant) return Big.Valid_Big_Integer
   is (Value (X.High) * Value (Radix) + Value (X.Low));
end Geometry;
