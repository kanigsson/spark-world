with SAT.Proofs;
with Ada.Command_Line;
with SAT;         use SAT;
with SMT.IDL;     use SMT.IDL;
with SMT.IDL.Solver;
with Test_Checks; use Test_Checks;

procedure IDL_Solver_Tests is
   Small : constant Boolean := Ada.Command_Line.Argument_Count > 0;

   procedure Compare
     (A        : Atom_Array;
      N        : Natural;
      L        : Literal_Array;
      E        : End_Array;
      Expected : Boolean)
   is
      M : Assignment (1 .. N);
      V : Value_Array (1 .. 3);
      R : Verdict;
   begin
      for Incremental in Boolean loop
         Solver.Solve (A, L, E, R, M, V, Incremental);
         Check ((R = Satisfiable) = Expected);
         if Expected then
            Check
              (Satisfies (L, E, M)
               and then Realizes (A, [1 .. A'Last => True], M, V));
         end if;
      end loop;
   end Compare;

   --  A triangle of strict inequalities. An independent truth
   --  table over integer values includes every weak ordering.
   A : constant Atom_Array := [(1, 2, -1), (2, 3, -1), (3, 1, -1)];
   function Possible (L : Literal_Array; E : End_Array) return Boolean is
   begin
      for X in 0 .. 2 loop
         for Y in 0 .. 2 loop
            for Z in 0 .. 2 loop
               if Satisfies (L, E, [X < Y, Y < Z, Z < X]) then
                  return True;
               end if;
            end loop;
         end loop;
      end loop;
      return False;
   end Possible;
begin
   Start ("SMT IDL", Stop_On_Fail => True);
   declare
      V        : Value_Array (1 .. 3);
      OK       : Boolean;
      M        : constant Assignment := [True, True, True];
      Proof    : constant SAT.Proofs.Certificate :=
        (0, 1, 4, [], [0], [1, 2, 3, 4], [4]);
      L        : constant Literal_Array := [1, 2, 3];
      E        : constant End_Array := [1, 2, 3];
      B        : constant End_Array := [1, 2, 3, 6];
      Extended : constant Literal_Array := [1, 2, 3, -1, -2, -3];
   begin
      Solver.Validate (A, L, E, Unsatisfiable, M, V, Extended, B, Proof, OK);
      Check (OK);
      Solver.Validate (A, L, E, Satisfiable, M, V, [], [], Proof, OK);
      Check (not OK);
      --  The same Boolean proof would work on a satisfiable theory.
      Solver.Validate
        ([(1, 2, -1), (2, 3, -1), (3, 1, 2)],
         L,
         E,
         Unsatisfiable,
         M,
         V,
         Extended,
         B,
         Proof,
         OK);
      Check (not OK);
      --  Original premise replaced, even though the supplied CNF refutes.
      Solver.Validate
        (A, [1, 2, -3], E, Unsatisfiable, M, V, Extended, B, Proof, OK);
      Check (not OK);
      Solver.Validate
        (A, L, E, Unsatisfiable, M, V, Extended, [1, 3, 2, 6], Proof, OK);
      Check (not OK);
   end;
   Compare ([], 0, [], [], True);
   Compare ([], 0, [], [0], False);
   --  The only legal theory value is true, even without any clause.
   Compare ([(1, 1, 0)], 1, [], [], True);
   Compare ([(1, 1, 0)], 1, [-1], [1], False);
   Compare (A, 3, [1, 2, 3], [1, 2, 3], False);
   Compare (A, 4, [4, -4, 1, -4, 2, -4, 3], [1, 3, 5, 7], False);
   Compare (A, 4, [4, 1, -4, 1, 2, 3], [2, 4, 5, 6], False);
   Compare (A, 4, [4, 1, -4, 2, 3], [2, 4, 5], True);
   for K in 0 .. (if Small then 16 else 3**9 - 1) loop
      declare
         Code : Natural := (if Small then (K * 1201) mod 3**9 else K);
         L    : Literal_Array (1 .. 9);
         E    : End_Array (1 .. 3);
         Used : Natural := 0;
      begin
         for J in E'Range loop
            for V in 1 .. 3 loop
               if Code mod 3 /= 0 then
                  Used := Used + 1;
                  L (Used) := (if Code mod 3 = 1 then V else -V);
               end if;
               Code := Code / 3;
            end loop;
            E (J) := Used;
         end loop;
         Compare (A, 3, L (1 .. Used), E, Possible (L (1 .. Used), E));
      end;
   end loop;
   Report;
end IDL_Solver_Tests;
