with Ada.Text_IO;       use Ada.Text_IO;
with Geometry;          use Geometry;
with Geometry.Polygons; use Geometry.Polygons;

procedure Polygon_Queries is
   package Coords is new Integer_IO (Coordinate);
   package Counts is new Integer_IO (Natural);
   function Read_Point return Point is
      P : Point;
   begin
      Coords.Get (P.X);
      Coords.Get (P.Y);
      return P;
   end Read_Point;
   N : Natural;
begin
   while not End_Of_File loop
      Counts.Get (N);
      declare
         P    : constant Point := Read_Point;
         Ring : Point_Array (5 .. N + 4);
         Hit  : Boolean := False;
      begin
         for V of Ring loop
            V := Read_Point;
         end loop;
         if N >= 4 then
            Hit := Intersects (Ring (5), Ring (6), Ring (7), Ring (8));
         end if;
         Put_Line
           (Location'Pos (Locate (Ring, P))'Image
            & " "
            & Signed_Twice_Area (Ring)'Image
            & Boolean'Pos (Hit)'Image);
         Skip_Line;
      end;
   end loop;
end Polygon_Queries;
