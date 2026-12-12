with SAT;
with SMT.IDL;     use SMT.IDL;
with Test_Checks; use Test_Checks;

procedure Cycle_Tests is
   A : constant Atom_Array :=
     [(1, 2, 5), (2, 3, 3), (3, 1, -9), (1, 3, 8), (3, 1, -8)];
   F : constant SAT.Assignment (A'Range) := [others => True];
   M : SAT.Assignment := F;
begin
   Start ("IDL certificates", Stop_On_Fail => True);
   Check (Negative_Cycle (A, F, M, [1, 2, 3]));
   Check (not Negative_Cycle (A, F, M, [1, 2, 5]));
   Check (not Negative_Cycle (A, F, M, [1, 3, 2]));
   Check (not Negative_Cycle (A, F, M, [3]));
   Check (not Negative_Cycle (A, F, M, []));
   Check (not Negative_Cycle (A, F, M, [7]));
   Check
     (not Negative_Cycle (A, [True, True, False, True, True], M, [1, 2, 3]));
   M (4) := False;
   Check (Negative_Cycle (A, F, M, [4, 1, 2]));
   Check (Select_Edge ((1, 2, Weight'First), False) = (2, 1, Weight'Last));
   Check (Select_Edge ((1, 2, Weight'Last), False) = (2, 1, Weight'First));
   Report;
end Cycle_Tests;
