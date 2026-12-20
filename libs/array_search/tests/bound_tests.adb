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

   --  Include every sorted string over {-1, 0, 1} up to length 24.
   Edge : Numbers (Positive'Last - 23 .. Positive'Last);
begin
   Start ("Array bounds");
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
