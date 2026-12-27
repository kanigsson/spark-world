with SAT.Proofs;
with Ada.Command_Line;
with Ada.Numerics.Discrete_Random;
with SAT;         use SAT;
with SAT.Reference;
with SAT.DIMACS;
with Test_Checks; use Test_Checks;

procedure Sat_Tests is
   Small : constant Boolean := Ada.Command_Line.Argument_Count > 0;
   --  Independently evaluate each clause against the bits of a counter.
   function Possible
     (N : Natural; L : Literal_Array; E : End_Array) return Boolean is
   begin
      for Bits in 0 .. 2**N - 1 loop
         declare
            I  : Positive := 1;
            OK : Boolean := True;
         begin
            for Last of E loop
               declare
                  Found : Boolean := False;
               begin
                  while I <= Last loop
                     Found :=
                       Found
                       or ((Bits / 2**(abs L (I) - 1)) mod 2
                           = Boolean'Pos (L (I) > 0));
                     I := I + 1;
                  end loop;
                  OK := OK and Found;
               end;
            end loop;
            if OK then
               return True;
            end if;
         end;
      end loop;
      return False;
   end Possible;

   procedure Compare (N : Natural; L : Literal_Array; E : End_Array) is
      M        : Assignment (1 .. N);
      R        : Verdict;
      Expected : constant Boolean := Possible (N, L, E);
   begin
      Reference.Solve (L, E, R, M);
      Check
        ((R = Satisfiable) = Expected
         and then (not Expected or else Satisfies (L, E, M)));
      Solve (L, E, R, M);
      Check
        ((R = Satisfiable) = Expected
         and then (not Expected or else Satisfies (L, E, M)));
   end Compare;

   procedure Check_Parser is
      use SAT.DIMACS;
      Text    : constant String := "p cnf 2 3" & ASCII.LF & "2 -1 0 0 1 0";
      L       : Literal_Array (1 .. 3);
      E       : End_Array (1 .. 3);
      N, A, B : Natural;
      Status  : Parse_Status;
   begin
      for I in 0 .. 3 loop
         for J in 0 .. 3 loop
            Parse (Text, L (1 .. I), E (1 .. J), N, A, B, Status);
            if I = 3 and J = 3 then
               Check
                 (Status = Success
                  and N = 2
                  and A = 3
                  and B = 3
                  and L = [2, -1, 1]
                  and E = [2, 2, 3]);
            else
               Check (Status = Capacity_Exceeded);
            end if;
         end loop;
      end loop;
   end Check_Parser;

   procedure Mixed_Clauses is
      subtype Draw is Natural range 0 .. 17;
      package Random is new Ada.Numerics.Discrete_Random (Draw);
      G : Random.Generator;
      L : Literal_Array (1 .. 120);
      E : End_Array (1 .. 40);
   begin
      Random.Reset (G, 4711);
      for C in E'Range loop
         E (C) := 3 * C;
      end loop;
      for Sample in 1 .. (if Small then 5 else 500) loop
         for X of L loop
            declare
               D : constant Draw := Random.Random (G);
            begin
               X := (if D < 9 then D + 1 else 8 - D);
            end;
         end loop;
         Compare (9, L, E);
      end loop;
   end Mixed_Clauses;

   procedure Implication_Chain is
      N : constant := 50_000;
      L : Literal_Array (1 .. 2 * N);
      E : End_Array (1 .. N + 1);
      R : Verdict;
      M : Assignment (1 .. N);
   begin
      L (1) := 1;
      E (1) := 1;
      for I in 2 .. N loop
         L (2 * I - 2) := 1 - I;
         L (2 * I - 1) := I;
         E (I) := 2 * I - 1;
      end loop;
      Solve (L (1 .. 2 * N - 1), E (1 .. N), R, M);
      Check (R = Satisfiable and then (for all B of M => B));
      L (2 * N) := -N;
      E (N + 1) := 2 * N;
      Solve (L, E, R, M);
      Check (R = Unsatisfiable);
   end Implication_Chain;

   --  Setting variable 1 false leaves a long queue of implications.
   --  The first and last consequences conflict. Retry with 1 true,
   --  then make the failing choice mandatory with a late root unit.
   procedure Fan_Out is
      N : constant := 130;
      L : Literal_Array (1 .. 4 * N + 3);
      E : End_Array (1 .. 2 * N + 2);
      R : Verdict;
      M : Assignment (1 .. 2 * N + 1);
   begin
      for I in 1 .. N loop
         L (4 * I - 3 .. 4 * I) := [1, I + 1, -(I + 1), N + I + 1];
         E (2 * I - 1) := 4 * I - 2;
         E (2 * I) := 4 * I;
      end loop;
      L (4 * N + 1 .. L'Last) := [-(N + 2), -(2 * N + 1), -1];
      E (2 * N + 1) := 4 * N + 2;
      E (2 * N + 2) := L'Last;
      Solve (L (1 .. L'Last - 1), E (1 .. E'Last - 1), R, M);
      Check
        (R = Satisfiable
         and then M (1)
         and then Satisfies (L (1 .. L'Last - 1), E (1 .. E'Last - 1), M));
      Solve (L, E, R, M);
      Check (R = Unsatisfiable);
   end Fan_Out;

   --  Every possible assignment is excluded by exactly one clause.
   --  The proof tree is large enough to exercise the restart path.
   procedure All_Excluded is
      N : constant := 12;
      L : Literal_Array (1 .. N * 2**N);
      E : End_Array (1 .. 2**N);
      R : Verdict;
      M : Assignment (1 .. N);
   begin
      for C in E'Range loop
         for V in M'Range loop
            L ((C - 1) * N + V) :=
              (if (C - 1) / 2**(V - 1) mod 2 = 0 then V else -V);
         end loop;
         E (C) := C * N;
      end loop;
      Solve (L, E, R, M);
      Check (R = Unsatisfiable);
      Solve (L (1 .. L'Last - N), E (1 .. E'Last - 1), R, M);
      Check (R = Satisfiable and then (for all X of M => X));
   end All_Excluded;

   procedure Enumerate (N, Count : Natural) is
      L           : Literal_Array (1 .. Count * N);
      E           : End_Array (1 .. Count);
      Used        : Natural;
      Code, Digit : Natural;
   begin
      --  For each variable in each clause, choose absent, positive or negative.
      for K in 0 .. 3**(N * Count) - 1 loop
         Code := K;
         Used := 0;
         for C in E'Range loop
            for V in 1 .. N loop
               Digit := Code mod 3;
               Code := Code / 3;
               if Digit /= 0 then
                  Used := Used + 1;
                  L (Used) := (if Digit = 1 then V else -V);
               end if;
            end loop;
            E (C) := Used;
         end loop;
         Compare (N, L (1 .. Used), E);
      end loop;
   end Enumerate;

   procedure Certificates is
      use SAT.Proofs;
      L    : constant Literal_Array := [1, 2, 1, -2, -1, 2, -1, -2];
      E    : constant End_Array := [2, 4, 6, 8];
      Good : constant Certificate :=
        (1, 2, 5, [1], [1, 1], [1, 2, 5, 3, 4], [2, 5]);
      P    : Certificate := Good;
      R    : Verdict;
      M    : Assignment (1 .. 2);
   begin
      Check (Refuted (L, E, 2, Good));
      Check (not Refuted (L, E, 2, (0, 0, 0, [], [], [], [])));
      Check (not Refuted (L, E, 2, (1, 1, 2, [1], [1], [1, 2], [2])));
      Check (Refuted ([], [0], 0, (0, 1, 1, [], [0], [1], [1])));
      Check (Refuted ([1, 1, -1], [2, 3], 1, (0, 1, 2, [], [0], [1, 2], [2])));
      Check (not Accepted ([1], [1], Satisfiable, [False], Good));
      Check (Accepted ([1], [1], Satisfiable, [True], Good));
      P.Literals (1) := -1;
      Check (not Refuted (L, E, 2, P));
      P.Literals (1) := 3;
      Check (not Refuted (L, E, 2, P));
      P := Good;
      P.Ends (1) := Natural'Last;
      Check (not Refuted (L, E, 2, P));
      P := Good;
      P.Last (1) := 6;
      Check (not Refuted (L, E, 2, P));
      P := Good;
      P.Hints (1) := 5;
      Check (not Refuted (L, E, 2, P));
      P := Good;
      P.Hints (4) := 0;
      Check (not Refuted (L, E, 2, P));
      --  Mutate every hint and every input literal independently.
      --  A changed proof can still be valid. Compare all acceptances.
      for J in L'Range loop
         for X in -2 .. 2 loop
            if X /= 0 then
               declare
                  A : Literal_Array := L;
               begin
                  A (J) := X;
                  Reference.Solve (A, E, R, M);
                  for I in Good.Hints'Range loop
                     for H in 0 .. 6 loop
                        P := Good;
                        P.Hints (I) := H;
                        Check
                          (not Refuted (A, E, 2, P) or else R = Unsatisfiable);
                     end loop;
                  end loop;
               end;
            end if;
         end loop;
      end loop;
   end Certificates;
begin
   Start ("SAT", Stop_On_Fail => True);
   Certificates;
   Check_Parser;
   Compare (0, [], []);
   Compare (0, [], [0]);
   Compare (4, [1, 1, -2, 2, -1, -1], [2, 4, 6]);
   Compare (3, [1, 1, -1, -2, 2], [3, 5]);
   Check (not Valid (1, [2], [1]));
   Check (not Valid (1, [1], [1, 0, 1]));
   Check (not Valid (1, [1], [0]));
   --  Both long reasons and the resolvent of two shorter reasons may
   --  exceed the learning limit. The search must still report UNSAT.
   Compare
     (2,
      [1, -2, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, 2],
      [1, 2, 15]);
   --  Independent split on 3,4 cannot fix the contradiction on 1,2.
   Compare (4, [1, 2, 1, -2, -1, 2, -1, -2, 3, 4], [2, 4, 6, 8, 10]);
   --  Sparse signed literals can share an occurrence bucket.
   Compare (5, [1, 5, -5, 1, -1, 5, -5, -1], [2, 4, 6, 8]);
   Mixed_Clauses;
   Enumerate (2, 3);
   if not Small then
      Compare
        (14,
         [1,
          2,
          3,
          4,
          5,
          6,
          7,
          8,
          9,
          10,
          11,
          12,
          13,
          -1,
          -2,
          -3,
          -4,
          -5,
          -6,
          -7,
          14,
          -8,
          -9,
          -10,
          -11,
          -12,
          -13,
          -14],
         [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 21, 28]);
      Fan_Out;
      Implication_Chain;
      All_Excluded;
      Enumerate (3, 3);
      Enumerate (2, 5);
   end if;
   Report;
end Sat_Tests;
