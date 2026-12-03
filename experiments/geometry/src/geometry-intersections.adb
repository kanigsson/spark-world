package body Geometry.Intersections
  with SPARK_Mode
is
   procedure Grid_Point (P, A, B : Point)
   with
     Ghost,
     Pre  => Polygons.On_Segment (P, A, B),
     Post => Lies_On (Integral (P), A, B)
   is
   begin
      null;
   end Grid_Point;

   procedure Convex_Combination (P : Rational_Point; A, B : Point; U, V : Wide)
   with
     Ghost,
     Pre  =>
       U >= 0
       and then V >= 0
       and then Value (P.Denominator) = Value (U) + Value (V)
       and then Value (P.X_Numerator)
                = Value (U)
                  * Value (Wide (A.X))
                  + Value (V) * Value (Wide (B.X))
       and then Value (P.Y_Numerator)
                = Value (U)
                  * Value (Wide (A.Y))
                  + Value (V) * Value (Wide (B.Y)),
     Post => Lies_On (P, A, B)
   is
   begin
      null;
   end Convex_Combination;

   procedure Affine_Dependence (A, B, C, D : Point)
   with
     Ghost,
     Post =>
       Value (Twice_Area (C, D, A)) - Value (Twice_Area (C, D, B))
       = Value (Twice_Area (A, B, D)) - Value (Twice_Area (A, B, C))
       and then Value (Twice_Area (C, D, A))
                * Value (Wide (B.X))
                - Value (Twice_Area (C, D, B)) * Value (Wide (A.X))
                = Value (Twice_Area (A, B, D))
                  * Value (Wide (C.X))
                  - Value (Twice_Area (A, B, C)) * Value (Wide (D.X))
       and then Value (Twice_Area (C, D, A))
                * Value (Wide (B.Y))
                - Value (Twice_Area (C, D, B)) * Value (Wide (A.Y))
                = Value (Twice_Area (A, B, D))
                  * Value (Wide (C.Y))
                  - Value (Twice_Area (A, B, C)) * Value (Wide (D.Y))
   is
      procedure Expand (O, P, Q : Point)
      with
        Post =>
          Value (Twice_Area (O, P, Q))
          = (Value (Wide (P.X)) - Value (Wide (O.X)))
            * (Value (Wide (Q.Y)) - Value (Wide (O.Y)))
            - (Value (Wide (P.Y)) - Value (Wide (O.Y)))
              * (Value (Wide (Q.X)) - Value (Wide (O.X)))
      is
      begin
         null;
      end Expand;
   begin
      Expand (C, D, A);
      Expand (C, D, B);
      Expand (A, B, C);
      Expand (A, B, D);
   end Affine_Dependence;

   function Crossing (A, B, C, D : Point) return Rational_Point
   with
     Pre  =>
       Polygons.Straddles (A, B, C, D)
       and then Polygons.Straddles (C, D, A, B),
     Post =>
       Lies_On (Crossing'Result, A, B) and then Lies_On (Crossing'Result, C, D)
   is
      U : constant Wide := abs Twice_Area (C, D, B);
      V : constant Wide := abs Twice_Area (C, D, A);
      X : constant Wide := U * Wide (A.X) + V * Wide (B.X);
      Y : constant Wide := U * Wide (A.Y) + V * Wide (B.Y);
      P : constant Rational_Point := (X, Y, U + V);
   begin
      Affine_Dependence (A, B, C, D);
      Convex_Combination (P, A, B, U, V);
      Convex_Combination
        (P, C, D, abs Twice_Area (A, B, D), abs Twice_Area (A, B, C));
      return P;
   end Crossing;

   function Intersection (A, B, C, D : Point) return Intersection_Result is
      Ends   : constant Point_Array := [A, B, C, D];
      Found  : Boolean := False;
      Lo, Hi : Point := A;
   begin
      for I in Ends'Range loop
         if Shared (Ends (I), A, B, C, D) then
            if not Found or else Before (Ends (I), Lo) then
               Lo := Ends (I);
            end if;
            if not Found or else Before (Hi, Ends (I)) then
               Hi := Ends (I);
            end if;
            Found := True;
         end if;
         pragma
           Loop_Invariant
             (Found
                = (for some J in Ends'First .. I =>
                     Shared (Ends (J), A, B, C, D)));
         pragma
           Loop_Invariant
             (if Found
                then
                  (for some J in Ends'First .. I => Lo = Ends (J))
                  and then (for some J in Ends'First .. I => Hi = Ends (J))
                  and then Shared (Lo, A, B, C, D)
                  and then Shared (Hi, A, B, C, D)
                  and then not Before (Hi, Lo));
         pragma
           Loop_Invariant
             (for all J in Ends'First .. I =>
                (if Shared (Ends (J), A, B, C, D)
                 then
                   not Before (Ends (J), Lo) and not Before (Hi, Ends (J))));
      end loop;
      if Found then
         if Lo = Hi then
            Grid_Point (Lo, A, B);
            Grid_Point (Lo, C, D);
            return (Single_Point, Integral (Lo));
         end if;
         return (Overlap, Lo, Hi);
      elsif Polygons.Straddles (A, B, C, D)
        and then Polygons.Straddles (C, D, A, B)
      then
         return (Single_Point, Crossing (A, B, C, D));
      else
         return (Form => Disjoint);
      end if;
   end Intersection;
end Geometry.Intersections;
