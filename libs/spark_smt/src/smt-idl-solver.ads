with SAT;

package SMT.IDL.Solver
  with SPARK_Mode, Always_Terminates
is
   use type SAT.Verdict;

   function Valid_Input
     (Nodes    : Natural;
      Atoms    : Atom_Array;
      Literals : SAT.Literal_Array;
      Ends     : SAT.End_Array;
      N        : Natural) return Boolean
   is (Valid (Nodes, Atoms)
       and then Atoms'Last <= N
       and then SAT.Valid (N, Literals, Ends));

   function Has_Model
     (Nodes    : Natural;
      Atoms    : Atom_Array;
      Literals : SAT.Literal_Array;
      Ends     : SAT.End_Array;
      N        : Natural) return Boolean
   with Ghost, Pre => Valid_Input (Nodes, Atoms, Literals, Ends, N);

   procedure Completeness
     (Atoms     : Atom_Array;
      Literals  : SAT.Literal_Array;
      Ends      : SAT.End_Array;
      Candidate : SAT.Assignment;
      Values    : Integers)
   with
     Ghost,
     Pre  =>
       Candidate'First = 1
       and then Candidate'Last >= 0
       and then Values'First = 1
       and then Values'Last >= 0
       and then Valid_Input
                  (Values'Last, Atoms, Literals, Ends, Candidate'Last)
       and then SAT.Satisfies (Literals, Ends, Candidate)
       and then Realizes (Atoms, [1 .. Atoms'Last => True], Candidate, Values),
     Post => Has_Model (Values'Last, Atoms, Literals, Ends, Candidate'Last);

   --  Variables 1 .. Atoms'Last are the truth values of the inequalities.
   --  Remaining variables are purely propositional.
   procedure Solve
     (Atoms       : Atom_Array;
      Literals    : SAT.Literal_Array;
      Ends        : SAT.End_Array;
      Result      : out SAT.Verdict;
      Model       : out SAT.Assignment;
      Values      : out Value_Array;
      Incremental : Boolean := True)
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then Values'First = 1
       and then Values'Last >= 0
       and then Valid_Input (Values'Last, Atoms, Literals, Ends, Model'Last),
     Post =>
       (if Result = SAT.Satisfiable
        then
          SAT.Satisfies (Literals, Ends, Model)
          and then (for all V of Values => V in -2**52 .. 0)
          and then Realizes (Atoms, [1 .. Atoms'Last => True], Model, Values)
        else not Has_Model (Values'Last, Atoms, Literals, Ends, Model'Last));
end SMT.IDL.Solver;
