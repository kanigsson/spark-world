with SAT.Modulo;
with SAT.Modulo.Engine;
with SMT.IDL.Theory;

package body SMT.IDL.Solver
  with SPARK_Mode
is
   type Problem (Nodes, Count : Natural) is record
      A : Atom_Array (1 .. Count);
   end record;

   function Describe (Nodes : Natural; A : Atom_Array) return Problem
   is ((Nodes, A'Last, A))
   with Pre => Valid (Nodes, A);

   function Fits (P : Problem; N : Natural) return Boolean
   is (Valid (P.Nodes, P.A) and then P.Count <= N);
   function All_Set (P : Problem) return SAT.Assignment
   is ([1 .. P.Count => True]);
   function Admits (P : Problem; M : SAT.Assignment) return Boolean
   is (Theory.Check (P.Nodes, P.A, All_Set (P), M).Consistent)
   with Pre => M'First = 1 and then M'Last >= 0 and then Fits (P, M'Last);

   --  An integer solution for the specification witness cannot realize
   --  the rejected signs of all the edges on a negative cycle.
   procedure Distinguish
     (P : Problem; M, W : SAT.Assignment; R : Theory.Result)
   with
     Ghost,
     Pre  =>
       M'First = 1
       and then M'Last >= 0
       and then Fits (P, M'Last)
       and then W'First = 1
       and then W'Last = M'Last
       and then R.Nodes = P.Nodes
       and then R.Atom_Count = P.Count
       and then R.Used <= P.Nodes
       and then Negative_Cycle (P.A, R.Conflict, M, R.Edges (1 .. R.Used)),
     Post =>
       (if Admits (P, W)
        then
          (for some I in P.A'Range => R.Conflict (I) and then W (I) /= M (I)))
   is
      S : constant Theory.Result :=
        Theory.Check (P.Nodes, P.A, All_Set (P), W);
      D : constant Integers (1 .. P.Nodes) :=
        [for I in 1 .. P.Nodes => Conversion.To_Big_Integer (S.Values (I))];
   begin
      if Admits (P, W)
        and then (for all I in P.A'Range =>
                    (if R.Conflict (I) then W (I) = M (I)))
      then
         pragma Assert (Realizes (P.A, All_Set (P), W, S.Values));
         for I in P.A'Range loop
            pragma
              Loop_Invariant
                (for all J in 1 .. I =>
                   (if R.Conflict (J)
                    then
                      (D (P.A (J).X) - D (P.A (J).Y)
                       <= Conversion.To_Big_Integer (P.A (J).Bound))
                      = M (J)));
         end loop;
         pragma Assert (Realizes (P.A, R.Conflict, M, D));
         Refute (P.A, R.Conflict, M, R.Edges (1 .. R.Used), D);
         pragma Assert (False);
      end if;
   end Distinguish;

   procedure Preserve (P : Problem; Source, Target : SAT.Assignment)
   with
     Ghost,
     Pre  =>
       Source'First = 1
       and then Source'Last >= 0
       and then Fits (P, Source'Last)
       and then Target'First = 1
       and then Target'Last = Source'Last
       and then SAT."=" (Source, Target)
       and then Admits (P, Source),
     Post => Admits (P, Target)
   is
      R : constant Theory.Result :=
        Theory.Check (P.Nodes, P.A, All_Set (P), Target);
   begin
      if not R.Consistent then
         Distinguish (P, Target, Source, R);
         pragma Assert (False);
      end if;
   end Preserve;

   package Rules is new SAT.Modulo (Problem, Fits, Admits, Preserve);

   function Has_Model
     (Nodes    : Natural;
      Atoms    : Atom_Array;
      Literals : SAT.Literal_Array;
      Ends     : SAT.End_Array;
      N        : Natural) return Boolean
   is (Rules.Has_Model (Describe (Nodes, Atoms), Literals, Ends, N));

   procedure Completeness
     (Atoms     : Atom_Array;
      Literals  : SAT.Literal_Array;
      Ends      : SAT.End_Array;
      Candidate : SAT.Assignment;
      Values    : Integers)
   is
      P : constant Problem := Describe (Values'Last, Atoms);
      R : constant Theory.Result :=
        Theory.Check (P.Nodes, P.A, All_Set (P), Candidate);
   begin
      if not R.Consistent then
         pragma Assert (Realizes (P.A, R.Conflict, Candidate, Values));
         Refute (P.A, R.Conflict, Candidate, R.Edges (1 .. R.Used), Values);
         pragma Assert (False);
      end if;
      Rules.Completeness (P, Literals, Ends, Candidate);
   end Completeness;

   function Atom_Count (P : Problem) return Natural
   is (P.Count);
   function Ready (P : Problem; Work : Value_Array) return Boolean
   is (Work'First = 1 and then Work'Last = P.Nodes);

   procedure Probe
     (P            : Problem;
      L            : SAT.Literal_Array;
      E            : SAT.End_Array;
      Fixed, Model : SAT.Assignment;
      Full         : Boolean;
      Work         : in out Value_Array;
      OK           : out Boolean;
      Core         : out SAT.Assignment)
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then SAT.Valid (Model'Last, L, E)
       and then Fixed'First = 1
       and then Fixed'Last = Model'Last
       and then Fits (P, Model'Last)
       and then Core'First = 1
       and then Core'Last = P.Count
       and then Ready (P, Work),
     Post =>
       Ready (P, Work)
       and then Rules.Valid_Answer (P, L, E, Model, Full, OK, Core)
   is
      R : constant Theory.Result :=
        (if Full
         then Theory.Check (P.Nodes, P.A, All_Set (P), Model)
         else Theory.Extend (P.A, Fixed, Model, Work));
      W : constant SAT.Assignment := Rules.Example (P, L, E, Model'Last)
      with Ghost;
   begin
      Core := R.Conflict;
      OK := R.Consistent;
      if OK then
         Work := R.Values;
      else
         Distinguish (P, Model, W, R);
      end if;
   end Probe;

   package Engine is new Rules.Engine (Value_Array, Atom_Count, Ready, Probe);

   procedure Solve
     (Atoms       : Atom_Array;
      Literals    : SAT.Literal_Array;
      Ends        : SAT.End_Array;
      Result      : out SAT.Verdict;
      Model       : out SAT.Assignment;
      Values      : out Value_Array;
      Incremental : Boolean := True)
   is
      P : constant Problem := Describe (Values'Last, Atoms);
   begin
      Values := [others => 0];
      Engine.Solve (P, Values, Literals, Ends, Result, Model, Incremental);
      --  A full probe leaves its potential in Values. Check it in
      --  one pass since the generic contract allows any ready cache.
      if Result = SAT.Satisfiable
        and then ((for some V of Values => V not in -2**52 .. 0)
                  or else not Realizes (Atoms, All_Set (P), Model, Values))
      then
         Values := Theory.Check (P.Nodes, P.A, All_Set (P), Model).Values;
      end if;
   end Solve;

   procedure Validate
     (Atoms    : Atom_Array;
      Literals : SAT.Literal_Array;
      Ends     : SAT.End_Array;
      Result   : SAT.Verdict;
      Model    : SAT.Assignment;
      Values   : out Value_Array;
      Extended : SAT.Literal_Array;
      Bounds   : SAT.End_Array;
      Proof    : SAT.Proofs.Certificate;
      Accepted : out Boolean)
   is
      P : constant Problem := Describe (Values'Last, Atoms);
   begin
      Values := [others => 0];
      if Result = SAT.Unsatisfiable then
         Engine.Check_Refutation
           (P,
            Values,
            Literals,
            Ends,
            Model'Last,
            Extended,
            Bounds,
            Proof,
            Accepted);
      else
         declare
            R : constant Theory.Result :=
              Theory.Check (P.Nodes, P.A, All_Set (P), Model);
         begin
            Values := R.Values;
            Accepted :=
              R.Consistent and then SAT.Satisfies (Literals, Ends, Model);
         end;
      end if;
   end Validate;
end SMT.IDL.Solver;
