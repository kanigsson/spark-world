with SAT;
with SMT.IDL.Relaxation; use SMT.IDL.Relaxation;

private package SMT.IDL.Cycles
  with SPARK_Mode, Always_Terminates
is
   procedure Extract
     (A     : Atom_Array;
      F, M  : SAT.Assignment;
      S     : State;
      Last  : Positive;
      Edges : out Path;
      Used  : out Positive)
   with
     Pre  =>
       S'Last >= 1
       and then Invariant (A, F, M, S, S'Last)
       and then Last in S'Range
       and then S (Last).Changed = S'Last
       and then Edges'First = 1
       and then Edges'Last = S'Last,
     Post =>
       Used <= Edges'Last and then Negative_Cycle (A, F, M, Edges (1 .. Used));
end SMT.IDL.Cycles;
