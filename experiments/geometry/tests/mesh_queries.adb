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
            Item := Next (P);
            for F of Mesh loop
               if not Item.Found or else F /= Item.Face then
                  raise Program_Error;
               end if;
               Item := Next (P, Item.Edge);
            end loop;
            if Item.Found then
               raise Program_Error;
            end if;
         end;
         Item := Next (P);
         for B in P'Range loop
            for C in P'Range loop
               declare
                  A : constant Natural := Reference_Opposite (P, B, C);
               begin
                  if A /= 0 then
                     if not Item.Found or else Item.Face /= (A, B, C) then
                        raise Program_Error;
                     end if;
                     Put
                       (Natural'Image (A - P'First)
                        & Natural'Image (B - P'First)
                        & Natural'Image (C - P'First));
                     Item := Next (P, Item.Edge);
                  end if;
               end;
            end loop;
         end loop;
         if Item.Found then
            raise Program_Error;
         end if;
         New_Line;
      end;
      Skip_Line;
   end loop;
end Mesh_Queries;
