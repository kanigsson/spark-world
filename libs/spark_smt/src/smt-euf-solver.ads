with SAT.Proofs;
with SAT;

package SMT.EUF.Solver
  with SPARK_Mode, Always_Terminates
is
   use type SAT.Verdict;

   function Valid_Input
     (Terms     : Term_Array;
      Arguments : Argument_Array;
      Atoms     : Atom_Array;
      Literals  : SAT.Literal_Array;
      Ends      : SAT.End_Array;
      N         : Natural) return Boolean
   is (Valid (Terms, Arguments, Atoms)
       and then Atoms'Last <= N
       and then SAT.Valid (N, Literals, Ends));

   function Has_Model
     (Terms     : Term_Array;
      Arguments : Argument_Array;
      Atoms     : Atom_Array;
      Literals  : SAT.Literal_Array;
      Ends      : SAT.End_Array;
      N         : Natural) return Boolean
   with Ghost, Pre => Valid_Input (Terms, Arguments, Atoms, Literals, Ends, N);

   procedure Completeness
     (Terms     : Term_Array;
      Arguments : Argument_Array;
      Atoms     : Atom_Array;
      Literals  : SAT.Literal_Array;
      Ends      : SAT.End_Array;
      Candidate : SAT.Assignment;
      Classes   : Partition)
   with
     Ghost,
     Pre  =>
       Candidate'First = 1
       and then Candidate'Last >= 0
       and then Valid_Input
                  (Terms, Arguments, Atoms, Literals, Ends, Candidate'Last)
       and then Classes'First = 1
       and then Classes'Last = Terms'Last
       and then SAT.Satisfies (Literals, Ends, Candidate)
       and then Realizes
                  (Terms,
                   Arguments,
                   Atoms,
                   [1 .. Atoms'Last => True],
                   Candidate,
                   Classes),
     Post =>
       Has_Model (Terms, Arguments, Atoms, Literals, Ends, Candidate'Last);

   --  Variables 1 .. Atoms'Last encode equality. The other variables
   --  are propositional. Incremental additionally checks partial models.
   procedure Solve
     (Terms       : Term_Array;
      Arguments   : Argument_Array;
      Atoms       : Atom_Array;
      Literals    : SAT.Literal_Array;
      Ends        : SAT.End_Array;
      Result      : out SAT.Verdict;
      Model       : out SAT.Assignment;
      Classes     : out Partition;
      Incremental : Boolean := True)
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid_Input
                  (Terms, Arguments, Atoms, Literals, Ends, Model'Last)
       and then Classes'First = 1
       and then Classes'Last = Terms'Last,
     Post =>
       (if Result = SAT.Satisfiable
        then
          SAT.Satisfies (Literals, Ends, Model)
          and then (for all V of Classes => V <= Terms'Last)
          and then Realizes
                     (Terms,
                      Arguments,
                      Atoms,
                      [1 .. Atoms'Last => True],
                      Model,
                      Classes)
        else
          not Has_Model (Terms, Arguments, Atoms, Literals, Ends, Model'Last));

   --  Check the external claim. For SAT reconstruct a concrete theory
   --  witness from the Boolean model. For UNSAT check theory lemmas and RUP.
   procedure Validate
     (Terms     : Term_Array;
      Arguments : Argument_Array;
      Atoms     : Atom_Array;
      Literals  : SAT.Literal_Array;
      Ends      : SAT.End_Array;
      Result    : SAT.Verdict;
      Model     : SAT.Assignment;
      Classes   : out Partition;
      Extended  : SAT.Literal_Array;
      Bounds    : SAT.End_Array;
      Proof     : SAT.Proofs.Certificate;
      Accepted  : out Boolean)
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid_Input
                  (Terms, Arguments, Atoms, Literals, Ends, Model'Last)
       and then Classes'First = 1
       and then Classes'Last = Terms'Last,
     Post =>
       (if Accepted
        then
          (if Result = SAT.Satisfiable
           then
             SAT.Satisfies (Literals, Ends, Model)
             and then (for all V of Classes => V <= Terms'Last)
             and then Realizes
                        (Terms,
                         Arguments,
                         Atoms,
                         [1 .. Atoms'Last => True],
                         Model,
                         Classes)
           else
             not Has_Model
                   (Terms, Arguments, Atoms, Literals, Ends, Model'Last)));
end SMT.EUF.Solver;
