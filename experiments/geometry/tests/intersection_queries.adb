with Ada.Text_IO;            use Ada.Text_IO;
with Geometry;               use Geometry;
with Geometry.Intersections; use Geometry.Intersections;

procedure Intersection_Queries is
   package Coords is new Integer_IO (Coordinate);
   function Read_Point return Point is
      P : Point;
   begin
      Coords.Get (P.X);
      Coords.Get (P.Y);
      return P;
   end Read_Point;
begin
   while not End_Of_File loop
      declare
         A : constant Point := Read_Point;
         B : constant Point := Read_Point;
         C : constant Point := Read_Point;
         D : constant Point := Read_Point;
         R : constant Intersection_Result := Intersection (A, B, C, D);
      begin
         case R.Form is
            when Disjoint     =>
               Put_Line ("none");

            when Single_Point =>
               Put_Line
                 ("point "
                  & R.Hit.X_Numerator'Image
                  & " "
                  & R.Hit.Y_Numerator'Image
                  & " "
                  & R.Hit.Denominator'Image);

            when Overlap      =>
               Put_Line
                 ("overlap "
                  & R.First.X'Image
                  & " "
                  & R.First.Y'Image
                  & " "
                  & R.Last.X'Image
                  & " "
                  & R.Last.Y'Image);
         end case;
         Skip_Line;
      end;
   end loop;
end Intersection_Queries;
