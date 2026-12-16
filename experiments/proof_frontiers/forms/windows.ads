package Windows
  with SPARK_Mode, Pure, Always_Terminates
is
   Width : constant := 32;

   --  Return the first matching index in the original string, or zero.
   function Find (S : String; From : Positive; Item : Character) return Natural
   with
     Pre  => From in S'Range and then S'Last - From >= Width - 1,
     Post =>
       (if Find'Result = 0
        then (for all J in From .. From + (Width - 1) => S (J) /= Item)
        else
          Find'Result in From .. From + (Width - 1)
          and then S (Find'Result) = Item
          and then (for all J in From .. Find'Result - 1 => S (J) /= Item));
end Windows;
