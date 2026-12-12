with Ada.Command_Line;
with SAT;
with SMT.EUF; use SMT.EUF;
with Test_Checks;

procedure EUF_Tests is
   procedure Expect (Condition : Boolean) renames Test_Checks.Check;
   Small : constant Boolean := Ada.Command_Line.Argument_Count > 0;

   --  Independently evaluate a partition by reconstructing each argument
   --  tuple, then checking that equal tuples have equal images.
   function Accepts
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment;
      P            : Partition) return Boolean
   is
      First : Positive := 1;
      Args  : Partition (A'Range);
   begin
      for C in E'Range loop
         if Fixed (C)
           and then ((P (E (C).Left) = P (E (C).Right)) /= Model (C))
         then
            return False;
         end if;
      end loop;
      for K in A'Range loop
         Args (K) := P (A (K));
      end loop;
      for I in T'Range loop
         declare
            Other : Positive := 1;
         begin
            for J in 1 .. I - 1 loop
               if T (I).Symbol = T (J).Symbol
                 and then P (I) /= P (J)
                 and then Args (First .. T (I).Last)
                          = Args (Other .. T (J).Last)
               then
                  return False;
               end if;
               Other := T (J).Last + 1;
            end loop;
         end;
         First := T (I).Last + 1;
      end loop;
      return True;
   end Accepts;

   --  Enumerate set partitions without repeating permutations of labels.
   function Possible
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment) return Boolean
   is
      P : Partition (T'Range);
      function Try (I : Positive; Used : Natural) return Boolean is
      begin
         if I > P'Last then
            return Accepts (T, A, E, Fixed, Model, P);
         end if;
         for Label in 1 .. Used + 1 loop
            P (I) := Label;
            if Try (I + 1, Natural'Max (Used, Label)) then
               return True;
            end if;
         end loop;
         return False;
      end Try;
   begin
      return Try (1, 0);
   end Possible;

   --  Recheck in reverse order, varying the unconstrained bits.
   --  Label numbers can differ, so compare the induced equivalence.
   procedure Incremental
     (T            : Term_Array;
      A            : Argument_Array;
      E            : Atom_Array;
      Fixed, Model : SAT.Assignment;
      Expected     : Result)
   is
      Used   : SAT.Assignment (Fixed'Range) := [others => False];
      Values : SAT.Assignment (Model'Range) := [for V of Model => not V];
      R      : Result := Check (T, A, E, Used, Values);
   begin
      for I in reverse E'Range loop
         if Fixed (I) then
            declare
               Next : SAT.Assignment := Used;
            begin
               Next (I) := True;
               R := Extend (T, A, E, Used, Values, R, Next, Model);
               Used := Next;
               Values := Model;
               exit when not R.Consistent;
            end;
         end if;
      end loop;
      Expect (R.Consistent = Expected.Consistent);
      if R.Consistent then
         Expect
           (for all I in T'Range =>
              (for all J in T'Range =>
                 (R.Classes (I) = R.Classes (J))
                 = (Expected.Classes (I) = Expected.Classes (J))));
      else
         Expect (for all I in E'Range => (if R.Conflict (I) then Used (I)));
         Expect (not Possible (T, A, E, R.Conflict, Model));
      end if;
   end Incremental;

   procedure Compare (T : Term_Array; A : Argument_Array; E : Atom_Array) is
      Fixed : SAT.Assignment (1 .. E'Length + 1) := [others => True];
      Model : SAT.Assignment (1 .. E'Length + 2) := [others => False];
   begin
      Expect (Valid (T, A, E));
      --  Each atom is free, fixed equal, or fixed disequal. Unrelated
      --  Boolean variables deliberately extend the assignment arrays.
      for Code in 0 .. 3**E'Length - 1 loop
         for I in E'Range loop
            declare
               Digit : constant Natural := (Code / 3**(I - 1)) mod 3;
            begin
               Fixed (I) := Digit /= 0;
               Model (I) := Digit = 1;
            end;
         end loop;
         declare
            R        : constant Result := Check (T, A, E, Fixed, Model);
            Negative : Natural := 0;
         begin
            Incremental (T, A, E, Fixed, Model, R);
            Expect (R.Consistent = Possible (T, A, E, Fixed, Model));
            if R.Consistent then
               Expect (Accepts (T, A, E, Fixed, Model, R.Classes));
               Expect (for all V of R.Conflict => not V);
            else
               Expect
                 (for all I in E'Range => (if R.Conflict (I) then Fixed (I)));
               Expect (not Possible (T, A, E, R.Conflict, Model));
               for I in E'Range loop
                  if R.Conflict (I) and not Model (I) then
                     Negative := Negative + 1;
                  end if;
               end loop;
               Expect (Negative = 1);
            end if;
         end;
      end loop;
   end Compare;
begin
   Test_Checks.Start ("EUF", Stop_On_Fail => True);
   Expect (not Valid ([(1, 1)], [1], []));
   Expect (not Valid ([(1, 0), (2, 1), (3, 0)], [1], []));
   Expect (not Valid ([(1, 0)], [1], []));
   Expect (not Valid ([(1, 0)], [], [(2, 1)]));
   Compare ([], [], []);
   Compare ([(1, 0), (1, 0)], [], [(1, 2), (1, 1)]);
   Compare ([(1, 0), (2, 0), (3, 0)], [], [(1, 2), (2, 3), (3, 1)]);
   Compare
     ([(1, 0), (2, 0), (3, 1), (3, 2)],
      [1, 2],
      [(1, 2), (3, 4), (3, 1), (2, 4)]);
   Compare
     ([(1, 0), (2, 0), (3, 3), (3, 6)], [1, 2, 1, 1, 1, 2], [(1, 2), (3, 4)]);
   if not Small then
      --  Force congruence through two layers and test reordered arguments.
      Compare
        ([(1, 0), (2, 0), (3, 1), (3, 2), (4, 4), (4, 6)],
         [1, 2, 1, 3, 2, 4],
         [(1, 2), (3, 4), (5, 6), (1, 3), (2, 4), (1, 6)]);
      Compare
        ([(1, 0), (2, 0), (3, 0), (4, 2), (4, 4), (4, 6)],
         [1, 2, 2, 1, 2, 3],
         [(1, 2), (2, 3), (1, 3), (4, 5), (5, 6), (4, 6)]);
   end if;
   Test_Checks.Report;
end EUF_Tests;
