with Ada.Text_IO;       use Ada.Text_IO;
with Geometry;          use Geometry;
with Geometry.Delaunay; use Geometry.Delaunay;

procedure Mesh_Queries is
   package Coords is new Integer_IO (Coordinate);
   package Counts is new Integer_IO (Natural);
   N : Natural;
begin
   while not End_Of_File loop
      Counts.Get (N);
      declare
         P    : Point_Array (9 .. N + 8);
         Item : Cursor;
      begin
         for V of P loop
            Coords.Get (V.X);
            Coords.Get (V.Y);
         end loop;
         declare
            Mesh : constant Triangle_Array := Triangulate (P);
         begin
            if Mesh /= Reference_Triangulate (P) then
               raise Program_Error;
            end if;
            Item := Next (P);
            for F of Mesh loop
               if not Item.Found or else F /= Item.Face then
                  raise Program_Error;
               end if;
               Put
                 (Natural'Image (F.A - P'First)
                  & Natural'Image (F.B - P'First)
                  & Natural'Image (F.C - P'First));
               Item := Next (P, Item.Edge);
            end loop;
            if Item.Found then
               raise Program_Error;
            end if;
         end;
         New_Line;
      end;
      Skip_Line;
   end loop;
end Mesh_Queries;
