with Ada.Text_IO;    use Ada.Text_IO;
with Geometry;       use Geometry;
with Geometry.Hulls; use Geometry.Hulls;

procedure Hull_Queries is
   package Coords is new Integer_IO (Coordinate);
   package Counts is new Integer_IO (Natural);
   N : Natural;
   procedure Write (Chain : Point_Array) is
   begin
      Put (Chain'Length'Image);
      for V of Chain loop
         Put (" " & V.X'Image & " " & V.Y'Image);
      end loop;
      New_Line;
   end Write;
begin
   while not End_Of_File loop
      Counts.Get (N);
      declare
         P : Point_Array (7 .. N + 6);
      begin
         for V of P loop
            Coords.Get (V.X);
            Coords.Get (V.Y);
         end loop;
         declare
            H : constant Boundary := Convex_Hull (P);
         begin
            Write (H.Lower_Chain);
            Write (H.Upper_Chain);
            if H.Lower_Chain /= Reference_Envelope (P, Lower)
              or else H.Upper_Chain /= Reference_Envelope (P, Upper)
            then
               raise Program_Error;
            end if;
         end;
      end;
      Skip_Line;
   end loop;
end Hull_Queries;
