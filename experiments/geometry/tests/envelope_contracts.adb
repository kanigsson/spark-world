with Ada.Text_IO;    use Ada.Text_IO;
with Geometry;       use Geometry;
with Geometry.Hulls; use Geometry.Hulls;

procedure Envelope_Contracts is
   package Count_IO is new Integer_IO (Natural);
   package Coord_IO is new Integer_IO (Coordinate);
   N, M, Direction, Expected : Natural;
begin
   while not End_Of_File loop
      Count_IO.Get (N);
      Count_IO.Get (M);
      Count_IO.Get (Direction);
      Count_IO.Get (Expected);
      declare
         Input    : Point_Array (3 .. N + 2);
         Proposal : Point_Array (5 .. M + 4);
      begin
         for Q of Input loop
            Coord_IO.Get (Q.X);
            Coord_IO.Get (Q.Y);
         end loop;
         for Q of Proposal loop
            Coord_IO.Get (Q.X);
            Coord_IO.Get (Q.Y);
         end loop;
         pragma
           Assert
             (Is_Envelope (Input, Proposal, Chain_Side'Val (Direction))
                = (Expected = 1));
      end;
      Skip_Line;
   end loop;
end Envelope_Contracts;
