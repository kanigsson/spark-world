with Ada.Text_IO;    use Ada.Text_IO;
with Geometry;       use Geometry;
with Geometry.Pairs; use Geometry.Pairs;

procedure Pair_Queries is
   package Coords is new Integer_IO (Coordinate);
   package Counts is new Integer_IO (Positive);
   N, First : Positive;
begin
   while not End_Of_File loop
      Counts.Get (N);
      Counts.Get (First);
      declare
         P : Point_Array (First .. First + (N - 1));
      begin
         for V of P loop
            Coords.Get (V.X);
            Coords.Get (V.Y);
         end loop;
         declare
            R : constant Index_Pair := Reference (P);
            B : constant Index_Pair := Closest (P);
         begin
            Put_Line
              (R.First'Image
               & R.Second'Image
               & B.First'Image
               & B.Second'Image);
         end;
      end;
      Skip_Line;
   end loop;
end Pair_Queries;
