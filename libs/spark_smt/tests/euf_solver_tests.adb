with SAT.Proofs;
with Ada.Command_Line;
with Test_Checks; use Test_Checks;
with SAT;         use SAT;
with SMT.EUF;     use SMT.EUF;
with SMT.EUF.Solver;

procedure EUF_Solver_Tests is

   Small          : constant Boolean := Ada.Command_Line.Argument_Count > 0;
   --  In a model over x, y, f(x), f(y), the only restriction on
   --  the two Boolean atoms is x=y implies f(x)=f(y).
   T              : constant Term_Array := [(1, 0), (2, 0), (3, 1), (3, 2)];
   A              : constant Argument_Array := [1, 2];
   E              : constant Atom_Array := [(1, 2), (3, 4)];
   procedure Trial (L : Literal_Array; Ends : End_Array) is
      Exists : Boolean := False;
      M      : Assignment (1 .. 3);
      P      : Partition (1 .. 4);
      R      : Verdict;
   begin
      for X in 0 .. 7 loop
         M := [for J in 1 .. 3 => ((X / 2**(J - 1)) mod 2) = 1];
         Exists :=
           Exists
           or else (Satisfies (L, Ends, M) and then (not M (1) or M (2)));
      end loop;
      for Mode in Boolean loop
         SMT.EUF.Solver.Solve (T, A, E, L, Ends, R, M, P, Mode);
         Test_Checks.Check ((R = Satisfiable) = Exists);
         Test_Checks.Check
           (if Exists
            then
              Satisfies (L, Ends, M)
              and then Realizes (T, A, E, [True, True], M, P));

      end loop;
   end Trial;
   L              : Literal_Array (1 .. 9);
   Ends           : End_Array (1 .. 3);
   K, Digit, Rest : Natural;
   M              : Assignment (1 .. 0);
   P              : Partition (1 .. 0);
   R              : Verdict;
begin
   Start ("SMT EUF", Stop_On_Fail => True);
   SMT.EUF.Solver.Solve ([], [], [], [], [], R, M, P);
   Test_Checks.Check (R = Satisfiable);
   SMT.EUF.Solver.Solve ([], [], [], [], [0], R, M, P);
   Test_Checks.Check (R = Unsatisfiable);
   declare
      V     : Partition (1 .. 4);
      OK    : Boolean;
      Model : constant Assignment := [True, False];
      Proof : constant SAT.Proofs.Certificate :=
        (0, 1, 3, [], [0], [1, 2, 3], [3]);
   begin
      Solver.Validate
        (T,
         A,
         E,
         [1, -2],
         [1, 2],
         Unsatisfiable,
         Model,
         V,
         [1, -2, -1, 2],
         [1, 2, 4],
         Proof,
         OK);
      Test_Checks.Check (OK);
      Solver.Validate
        (T, A, E, [1, -2], [1, 2], Satisfiable, Model, V, [], [], Proof, OK);
      Test_Checks.Check (not OK);
      --  Changing f(y) to g(y) makes the proposed congruence invalid.
      Solver.Validate
        ([(1, 0), (2, 0), (3, 1), (4, 2)],
         A,
         E,
         [1, -2],
         [1, 2],
         Unsatisfiable,
         Model,
         V,
         [1, -2, -1, 2],
         [1, 2, 4],
         Proof,
         OK);
      Test_Checks.Check (not OK);
   end;
   Trial ([1, -2], [1, 2]);
   Trial ([-1, 2], [1, 2]);
   Trial ([1, -2, 3, -3], [2, 4]);
   Trial ([1, 1, 3, -2, -2, -3], [2, 4, 6]);
   for Code in 0 .. (if Small then 20 else 3**9 - 1) loop
      Rest := (if Small then Code * 937 mod 3**9 else Code);
      K := 0;
      for C in 1 .. 3 loop
         for V in 1 .. 3 loop
            Digit := Rest mod 3;
            Rest := Rest / 3;
            if Digit /= 0 then
               K := K + 1;
               L (K) := (if Digit = 1 then V else -V);
            end if;
         end loop;
         Ends (C) := K;
      end loop;
      Trial (L (1 .. K), Ends);
   end loop;
   Report;
end EUF_Solver_Tests;
