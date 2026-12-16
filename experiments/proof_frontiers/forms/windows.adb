package body Windows
  with SPARK_Mode
is
   function Equal (A, B : Character) return Boolean
   is (A = B);

   function Find (S : String; From : Positive; Item : Character) return Natural
   is
      Last  : constant Positive := From + (Width - 1);
      Field : constant String (1 .. Width) := S (From .. Last);
      Hit   : Natural := 0;
   begin
      for I in 1 .. Width loop
         if Equal (Field (I), Item) then
            Hit := I;
            exit;
         end if;
         pragma
           Loop_Invariant
             (for all J in From .. From + (I - 1) => S (J) /= Item);
      end loop;
      return (if Hit = 0 then 0 else From + (Hit - 1));
   end Find;
end Windows;
