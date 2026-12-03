with Ada.Text_IO; use Ada.Text_IO;
with Geometry;    use Geometry;

procedure Kernel_Queries is
   package Numbers is new Integer_IO (Coordinate);
   function Read_Point return Point is
      P : Point;
   begin
      Numbers.Get (P.X);
      Numbers.Get (P.Y);
      return P;
   end Read_Point;
begin
   while not End_Of_File loop
      declare
         A : constant Point := Read_Point;
         B : constant Point := Read_Point;
         C : constant Point := Read_Point;
         D : constant Point := Read_Point;
      begin
         Put_Line
           (Twice_Area (A, B, C)'Image
            & Squared_Distance (A, B)'Image
            & Sign'Pos (Compare_Distances (A, B, C, D))'Image
            & Sign'Pos (In_Circle (A, B, C, D))'Image
            & " "
            & Big.To_String (Value (Circle_Determinant (A, B, C, D))));
         Skip_Line;
      end;
   end loop;
end Kernel_Queries;
