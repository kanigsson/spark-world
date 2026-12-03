with Geometry.Polygons;

package Geometry.Intersections
  with SPARK_Mode
is
   type Rational_Point is record
      X_Numerator, Y_Numerator : Wide range -2**99 .. 2**99;
      Denominator              : Wide range 1 .. 2**66;
   end record;
   type Kind is (Disjoint, Single_Point, Overlap);
   type Intersection_Result (Form : Kind := Disjoint) is record
      case Form is
         when Disjoint =>
            null;

         when Single_Point =>
            Hit : Rational_Point;

         when Overlap =>
            First, Last : Point;
      end case;
   end record;
   function Integral (P : Point) return Rational_Point
   is (Wide (P.X), Wide (P.Y), 1);

   function Lies_On (P : Rational_Point; A, B : Point) return Boolean
   is (declare
         D : constant Big.Valid_Big_Integer := Value (P.Denominator);
         X : constant Big.Valid_Big_Integer := Value (P.X_Numerator);
         Y : constant Big.Valid_Big_Integer := Value (P.Y_Numerator);
       begin
         D * Value (Wide (Coordinate'Min (A.X, B.X))) <= X
         and X <= D * Value (Wide (Coordinate'Max (A.X, B.X)))
         and D * Value (Wide (Coordinate'Min (A.Y, B.Y))) <= Y
         and Y <= D * Value (Wide (Coordinate'Max (A.Y, B.Y)))
         and Value (DX (B, A)) * (Y - D * Value (Wide (A.Y)))
             = Value (DY (B, A)) * (X - D * Value (Wide (A.X))))
   with Ghost;

   function Shared (Q, A, B, C, D : Point) return Boolean
   is (Polygons.On_Segment (Q, A, B) and then Polygons.On_Segment (Q, C, D));
   function Is_Intersection
     (A, B, C, D : Point; R : Intersection_Result) return Boolean
   is (declare
         Ends : constant Point_Array := [A, B, C, D];
       begin
         (case R.Form is
            when Disjoint     => not Polygons.Intersects (A, B, C, D),
            when Single_Point =>
              Lies_On (R.Hit, A, B)
              and then Lies_On (R.Hit, C, D)
              and then (for all Q of Ends =>
                          (if Shared (Q, A, B, C, D)
                           then
                             Value (R.Hit.X_Numerator)
                             = Value (R.Hit.Denominator) * Value (Wide (Q.X))
                             and Value (R.Hit.Y_Numerator)
                                 = Value (R.Hit.Denominator)
                                   * Value (Wide (Q.Y)))),
            when Overlap      =>
              Before (R.First, R.Last)
              and then (for some Q of Ends => R.First = Q)
              and then (for some Q of Ends => R.Last = Q)
              and then Shared (R.First, A, B, C, D)
              and then Shared (R.Last, A, B, C, D)
              and then (for all Q of Ends =>
                          (if Shared (Q, A, B, C, D)
                           then
                             not Before (Q, R.First)
                             and not Before (R.Last, Q)))))
   with Ghost;
   function Intersection (A, B, C, D : Point) return Intersection_Result
   with
     Post =>
       Is_Intersection (A, B, C, D, Intersection'Result)
       and then (Intersection'Result.Form /= Disjoint)
                = Polygons.Intersects (A, B, C, D);
end Geometry.Intersections;
