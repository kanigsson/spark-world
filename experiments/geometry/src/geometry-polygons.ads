package Geometry.Polygons
  with SPARK_Mode
is
   function Between (V, A, B : Coordinate) return Boolean
   is (V in Coordinate'Min (A, B) .. Coordinate'Max (A, B));

   function On_Segment (P, A, B : Point) return Boolean
   is (Between (P.X, A.X, B.X)
       and then Between (P.Y, A.Y, B.Y)
       and then Orientation (A, B, P) = Zero);

   function Straddles (Start, Finish, P, Q : Point) return Boolean
   is (Orientation (Start, Finish, P) /= Zero
       and then Orientation (Start, Finish, Q) /= Zero
       and then Orientation (Start, Finish, P)
                /= Orientation (Start, Finish, Q));

   function Intersects (A, B, C, D : Point) return Boolean
   with
     Post =>
       Intersects'Result
       = (On_Segment (A, C, D)
          or On_Segment (B, C, D)
          or On_Segment (C, A, B)
          or On_Segment (D, A, B)
          or (Straddles (A, B, C, D) and Straddles (C, D, A, B)));

   type Location is (Outside, Boundary, Inside);

   function Previous (Ring : Point_Array; I : Positive) return Positive
   is (if I = Ring'First then Ring'Last else I - 1)
   with Pre => I in Ring'Range;

   --  The positive horizontal ray through P. Include the lower endpoint of
   --  the edge's y interval and exclude the upper endpoint.
   function Crosses_Ray (P, A, B : Point) return Boolean
   is ((A.Y <= P.Y
        and then P.Y < B.Y
        and then Orientation (A, B, P) = Positive_Sign)
       or else (B.Y <= P.Y
                and then P.Y < A.Y
                and then Orientation (A, B, P) = Negative));

   function Crossings
     (Ring : Point_Array; P : Point; N : Natural) return Natural
   with
     Ghost,
     Pre                => N <= Ring'Length,
     Post               =>
       Crossings'Result <= N
       and then Crossings'Result
                = (if N = 0
                   then 0
                   else
                     (declare
                        I : constant Positive := Ring'First + (N - 1);
                      begin
                        Crossings (Ring, P, N - 1)
                        + Boolean'Pos
                            (Crosses_Ray
                               (P, Ring (Previous (Ring, I)), Ring (I))))),
     Subprogram_Variant => (Decreases => N);
   function Locate (Ring : Point_Array; P : Point) return Location
   with
     Post =>
       Locate'Result
       = (if (for some I in Ring'Range =>
                On_Segment (P, Ring (Previous (Ring, I)), Ring (I)))
          then Boundary
          elsif Crossings (Ring, P, Ring'Length) mod 2 = 1
          then Inside
          else Outside);

   function Shoelace_Sum
     (Ring : Point_Array; N : Natural) return Big.Valid_Big_Integer
   with
     Ghost,
     Pre                => N <= Ring'Length,
     Subprogram_Variant => (Decreases => N),
     Post               =>
       Shoelace_Sum'Result
       = (if N = 0
          then 0
          else
            (declare
               I : constant Positive := Ring'First + (N - 1);
               A : constant Point := Ring (Previous (Ring, I));
               B : constant Point := Ring (I);
             begin
               Shoelace_Sum (Ring, N - 1)
               + Value (Wide (A.X)) * Value (Wide (B.Y))
               - Value (Wide (A.Y)) * Value (Wide (B.X))));
   function Signed_Twice_Area (Ring : Point_Array) return Wide
   with
     Post =>
       Value (Signed_Twice_Area'Result) = Shoelace_Sum (Ring, Ring'Length);
end Geometry.Polygons;
