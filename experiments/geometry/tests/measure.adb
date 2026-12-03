with Geometry.Polygons;
with Geometry.Intersections;
with Ada.Command_Line;  use Ada.Command_Line;
with Ada.Text_IO;       use Ada.Text_IO;
with Bench_Timing;      use Bench_Timing;
with Interfaces;        use Interfaces;
with Geometry;          use Geometry;
with Geometry.Pairs;    use Geometry.Pairs;
with Geometry.Pairs.Measure_Build;
with Geometry.Hulls;    use Geometry.Hulls;
with Geometry.Delaunay; use Geometry.Delaunay;

procedure Measure is
   Mode    : constant String := Argument (1);
   N       : constant Positive := Positive'Value (Argument (2));
   Repeats : constant Positive := Positive'Value (Argument (3));
   Full    : constant Boolean :=
     Argument_Count = 4 and then Argument (4) = "full";
   State   : Unsigned_32 := 123456789;
   function Next return Coordinate is
   begin
      State := State xor Shift_Left (State, 13);
      State := State xor Shift_Right (State, 17);
      State := State xor Shift_Left (State, 5);
      return
        (if Full
         then Coordinate (Wide (State) - 2**31)
         else Coordinate (State mod 2**20) - 2**19);
   end Next;
   P       : Point_Array (1 .. N);
   Sum     : Wide := 0;
   Ring    : constant Point_Array :=
     [(-400_000, -200_000),
      (0, -450_000),
      (400_000, -200_000),
      (300_000, 100_000),
      (450_000, 350_000),
      (0, 200_000),
      (-450_000, 350_000),
      (-300_000, 100_000)];
begin
   for V of P loop
      V.X := Next;
      V.Y := Next;
   end loop;
   declare
      Start : constant Stopwatch := Started;
   begin
      for R in 1 .. Repeats loop
         if Mode = "closest" or Mode = "reference" then
            declare
               B : constant Index_Pair :=
                 (if Mode = "closest" then Closest (P) else Reference (P));
            begin
               Sum := Sum + Separation (P, B);
            end;
         elsif Mode = "mesh" then
            declare
               Item : Cursor := Next (P);
            begin
               while Item.Found loop
                  Sum := Sum + 1;
                  Item := Next (P, Item.Edge);
               end loop;
            end;
         elsif Mode = "triangulate" then
            Sum := Sum + Wide (Triangulate (P)'Length);
         elsif Mode = "mesh_ref" then
            for B in P'Range loop
               for C in P'Range loop
                  if Reference_Opposite (P, B, C) /= 0 then
                     Sum := Sum + 1;
                  end if;
               end loop;
            end loop;
         elsif Mode = "hull" then
            declare
               H : constant Boundary := Convex_Hull (P);
            begin
               Sum := Sum + Wide (H.Lower_Count) + Wide (H.Upper_Count);
            end;
         elsif Mode = "hull_ref" then
            Sum :=
              Sum
              + Wide (Reference_Envelope (P, Lower)'Length)
              + Wide (Reference_Envelope (P, Upper)'Length);
         elsif Mode = "build" then
            Sum := Sum + Wide (Measure_Build (P));
         elsif Mode = "orientation" then
            for I in 3 .. N loop
               Sum :=
                 Sum + Sign'Pos (Orientation (P (I - 2), P (I - 1), P (I)));
            end loop;
         elsif Mode = "distance" then
            for I in 4 .. N loop
               Sum :=
                 Sum
                 + Sign'Pos
                     (Compare_Distances
                        (P (I - 3), P (I - 2), P (I - 1), P (I)));
            end loop;
         elsif Mode = "intersects" then
            for I in 4 .. N loop
               Sum :=
                 Sum
                 + Boolean'Pos
                     (Geometry.Polygons.Intersects
                        (P (I - 3), P (I - 2), P (I - 1), P (I)));
            end loop;
         elsif Mode = "construct" then
            for I in 4 .. N loop
               Sum :=
                 Sum
                 + Geometry.Intersections.Kind'Pos
                     (Geometry.Intersections.Intersection
                        (P (I - 3), P (I - 2), P (I - 1), P (I))
                        .Form);
            end loop;
         elsif Mode = "locate" then
            for V of P loop
               Sum :=
                 Sum
                 + Geometry.Polygons.Location'Pos
                     (Geometry.Polygons.Locate (Ring, V));
            end loop;
         elsif Mode = "area" then
            Sum := Sum + Geometry.Polygons.Signed_Twice_Area (P);
         elsif Mode = "circle" then
            for I in 4 .. N loop
               Sum :=
                 Sum
                 + Sign'Pos
                     (In_Circle (P (I - 3), P (I - 2), P (I - 1), P (I)));
            end loop;
         elsif Mode = "det" then
            for I in 4 .. N loop
               Sum :=
                 Sum
                 + Sign'Pos
                     (Sign_Of
                        (Circle_Determinant
                           (P (I - 3), P (I - 2), P (I - 1), P (I))));
            end loop;
         else
            raise Program_Error;
         end if;
      end loop;
      Put_Line (Duration'Image (Elapsed (Start)) & Sum'Image);
   end;
   declare
      Status : File_Type;
   begin
      Open (Status, In_File, "/proc/self/status");
      while not End_Of_File (Status) loop
         declare
            Line : constant String := Get_Line (Status);
         begin
            if Line'Length >= 6 and then Line (1 .. 6) = "VmHWM:" then
               Put_Line (Line);
            end if;
         end;
      end loop;
      Close (Status);
   end;
end Measure;
