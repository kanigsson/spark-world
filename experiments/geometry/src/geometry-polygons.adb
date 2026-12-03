package body Geometry.Polygons
  with SPARK_Mode
is
   function Intersects (A, B, C, D : Point) return Boolean is
      S : constant Sign := Orientation (A, B, C);
      T : constant Sign := Orientation (A, B, D);
   begin
      if S = Zero and then On_Segment (C, A, B) then
         return True;
      end if;
      if T = Zero and then On_Segment (D, A, B) then
         return True;
      end if;
      return
        On_Segment (A, C, D)
        or else On_Segment (B, C, D)
        or else (S /= Zero
                 and then T /= Zero
                 and then S /= T
                 and then Straddles (C, D, A, B));
   end Intersects;

   function Crossings
     (Ring : Point_Array; P : Point; N : Natural) return Natural is
   begin
      if N = 0 then
         return 0;
      end if;
      declare
         I : constant Positive := Ring'First + (N - 1);
      begin
         return
           Crossings (Ring, P, N - 1)
           + Boolean'Pos
               (Crosses_Ray (P, Ring (Previous (Ring, I)), Ring (I)));
      end;
   end Crossings;

   function Locate (Ring : Point_Array; P : Point) return Location is
      Odd : Boolean := False;
   begin
      for I in Ring'Range loop
         pragma
           Loop_Invariant
             (Odd = (Crossings (Ring, P, I - Ring'First) mod 2 = 1));
         pragma
           Loop_Invariant
             (for all J in Ring'First .. I - 1 =>
                not On_Segment (P, Ring (Previous (Ring, J)), Ring (J)));
         declare
            A : constant Point := Ring (Previous (Ring, I));
            B : constant Point := Ring (I);
         begin
            if On_Segment (P, A, B) then
               return Boundary;
            end if;
            if Crosses_Ray (P, A, B) then
               Odd := not Odd;
            end if;
         end;
         pragma
           Assert (Odd = (Crossings (Ring, P, I - Ring'First + 1) mod 2 = 1));
      end loop;
      return (if Odd then Inside else Outside);
   end Locate;

   function Shoelace_Sum
     (Ring : Point_Array; N : Natural) return Big.Valid_Big_Integer is
   begin
      if N = 0 then
         return 0;
      end if;
      declare
         I : constant Positive := Ring'First + (N - 1);
         A : constant Point := Ring (Previous (Ring, I));
         B : constant Point := Ring (I);
      begin
         return
           Shoelace_Sum (Ring, N - 1)
           + Value (Wide (A.X)) * Value (Wide (B.Y))
           - Value (Wide (A.Y)) * Value (Wide (B.X));
      end;
   end Shoelace_Sum;

   function Signed_Twice_Area (Ring : Point_Array) return Wide is
      Total : Wide := 0;
   begin
      for I in Ring'Range loop
         pragma Loop_Invariant (abs Total <= Wide (I - Ring'First) * 2**65);
         pragma
           Loop_Invariant
             (Value (Total) = Shoelace_Sum (Ring, I - Ring'First));
         declare
            A : constant Point := Ring (Previous (Ring, I));
            B : constant Point := Ring (I);
         begin
            Total :=
              Total
              + Determinant (Wide (A.X), Wide (A.Y), Wide (B.X), Wide (B.Y));
         end;
         pragma
           Assert (Value (Total) = Shoelace_Sum (Ring, I - Ring'First + 1));
      end loop;
      return Total;
   end Signed_Twice_Area;
end Geometry.Polygons;
