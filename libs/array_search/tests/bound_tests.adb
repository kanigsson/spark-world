with Search_Examples; use Search_Examples;
with Test_Checks;     use Test_Checks;

procedure Bound_Tests is
   procedure Compare_With_Linear (Data : Numbers) is
      L, U : Natural;
   begin
      for Target in -2 .. 2 loop
         L := 0;
         U := 0;
         for Item of Data loop
            if Item < Target then
               L := L + 1;
            end if;
            if Item <= Target then
               U := U + 1;
            end if;
         end loop;
         Check (Ascending.Lower_Bound (Data, Target) = L);
         Check (Ascending.Upper_Bound (Data, Target) = U);
         Check (Count (Data, Target) = U - L);
      end loop;
   end Compare_With_Linear;

   procedure Test_Sort is
      Empty    : Numbers (9 .. 2);
      Items    : Pairs (17 .. 21) := [(1, 1), (3, 2), (2, 3), (3, 4), (1, 5)];
      Original : constant Pairs := Items;
   begin
      Number_Sort.Sort (Empty);
      Check (Empty'Length = 0);
      Pair_Sort.Sort (Items);
      for I in Items'Range loop
         Check (I = Items'First or else Items (I - 1).Key >= Items (I).Key);
         Check (for some X of Items => X = Original (I));
      end loop;
      for Size in 1 .. 7 loop
         for Code in 0 .. 3**Size - 1 loop
            declare
               Data : Numbers (Positive'Last - (Size - 1) .. Positive'Last);
               Hist : array (-1 .. 1) of Natural := [others => 0];
               Rest : Natural := Code;
            begin
               for X of Data loop
                  X := Rest mod 3 - 1;
                  Rest := Rest / 3;
                  Hist (X) := Hist (X) + 1;
               end loop;
               Number_Sort.Sort (Data);
               for I in Data'Range loop
                  Check (I = Data'First or else Data (I - 1) <= Data (I));
                  Hist (Data (I)) := Hist (Data (I)) - 1;
               end loop;
               Check (for all N of Hist => N = 0);
            end;
         end loop;
      end loop;
   end Test_Sort;

   --  Include every sorted string over {-1, 0, 1} up to length 24.
   Edge : Numbers (Positive'Last - 23 .. Positive'Last);
begin
   Start ("Array search and sorting");
   Test_Sort;
   Compare_With_Linear ([9 .. 2 => 0]);
   for Size in 1 .. Edge'Length loop
      for L in 0 .. Size loop
         for U in L .. Size loop
            for Offset in 0 .. Size - 1 loop
               Edge (Edge'Last - (Size - 1 - Offset)) :=
                 (if Offset < L then -1 elsif Offset < U then 0 else 1);
            end loop;
            Compare_With_Linear (Edge (Edge'Last - (Size - 1) .. Edge'Last));
         end loop;
      end loop;
   end loop;
   Report;
end Bound_Tests;
