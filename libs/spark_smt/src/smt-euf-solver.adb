with SAT.Modulo;
with SAT.Modulo.Engine;

package body SMT.EUF.Solver
  with SPARK_Mode
is
   use type SAT.Assignment;

   type Problem (NT, NA, NE : Natural) is record
      Terms     : Term_Array (1 .. NT);
      Arguments : Argument_Array (1 .. NA);
      Atoms     : Atom_Array (1 .. NE);
   end record;

   function Pack
     (T : Term_Array; A : Argument_Array; E : Atom_Array) return Problem
   is ((T'Last, A'Last, E'Last, T, A, E))
   with Pre => Valid (T, A, E);

   function Fits (P : Problem; N : Natural) return Boolean
   is (P.NE <= N and then Valid (P.Terms, P.Arguments, P.Atoms));

   function All_Set (P : Problem) return SAT.Assignment
   is ([1 .. P.NE => True]);

   function Full_Check (P : Problem; M : SAT.Assignment) return EUF.Result
   is (Check (P.Terms, P.Arguments, P.Atoms, All_Set (P), M))
   with Pre => M'First = 1 and then M'Last >= 0 and then Fits (P, M'Last);

   function Admits (P : Problem; Model : SAT.Assignment) return Boolean
   is (Model'First = 1
       and then Model'Last >= 0
       and then Fits (P, Model'Last)
       and then Full_Check (P, Model).Consistent);

   procedure Admit (P : Problem; M : SAT.Assignment; Classes : Partition)
   with
     Ghost,
     Pre  =>
       M'First = 1
       and then M'Last >= 0
       and then Fits (P, M'Last)
       and then Classes'First = 1
       and then Classes'Last = P.NT
       and then Realizes
                  (P.Terms, P.Arguments, P.Atoms, All_Set (P), M, Classes),
     Post => Admits (P, M)
   is
      R : constant EUF.Result := Full_Check (P, M);
   begin
      if not R.Consistent then
         pragma
           Assert
             (Realizes
                (P.Terms, P.Arguments, P.Atoms, R.Conflict, M, Classes));
         EUF.Completeness
           (P.Terms, P.Arguments, P.Atoms, All_Set (P), M, Classes);
         pragma Assert (False);
      end if;
   end Admit;

   --  Extensional equality of assignments preserves the chosen
   --  witness partition, even if their storage differs.
   procedure Preserve (P : Problem; Source, Target : SAT.Assignment)
   with
     Ghost,
     Pre  =>
       Source'First = 1
       and then Source'Last >= 0
       and then Fits (P, Source'Last)
       and then Target'First = 1
       and then Target'Last = Source'Last
       and then Source = Target
       and then Admits (P, Source),
     Post => Admits (P, Target)
   is
      R : constant EUF.Result := Full_Check (P, Source);
   begin
      Admit (P, Target, R.Classes);
   end Preserve;

   package Rules is new SAT.Modulo (Problem, Fits, Admits, Preserve);

   function Has_Model
     (Terms     : Term_Array;
      Arguments : Argument_Array;
      Atoms     : Atom_Array;
      Literals  : SAT.Literal_Array;
      Ends      : SAT.End_Array;
      N         : Natural) return Boolean
   is (Rules.Has_Model (Pack (Terms, Arguments, Atoms), Literals, Ends, N));

   procedure Completeness
     (Terms     : Term_Array;
      Arguments : Argument_Array;
      Atoms     : Atom_Array;
      Literals  : SAT.Literal_Array;
      Ends      : SAT.End_Array;
      Candidate : SAT.Assignment;
      Classes   : Partition)
   is
      P : constant Problem := Pack (Terms, Arguments, Atoms);
   begin
      Admit (P, Candidate, Classes);
      Rules.Completeness (P, Literals, Ends, Candidate);
   end Completeness;

   function Atom_Count (P : Problem) return Natural
   is (P.NE);

   --  Keep the last successful partition. A backtrack can invalidate
   --  some of its supporting assumptions, requiring a fresh check.
   type Workspace (NT, NE : Natural) is record
      Present      : Boolean;
      Mask, Values : SAT.Assignment (1 .. NE);
      Previous     : EUF.Result (NT, NE);
   end record;

   function Ready (P : Problem; Work : Workspace) return Boolean
   is (Work.NT = P.NT
       and then Work.NE = P.NE
       and then (if Work.Present
                 then
                   Certified
                     (P.Terms,
                      P.Arguments,
                      P.Atoms,
                      Work.Mask,
                      Work.Values,
                      Work.Previous)))
   with Ghost;

   function Reusable
     (Work : Workspace; Mask, Values : SAT.Assignment) return Boolean
   is (Work.Present
       and then (for all I in Work.Mask'Range =>
                   (if Work.Mask (I)
                    then Mask (I) and (Values (I) = Work.Values (I)))))
   with
     Pre =>
       Mask'First = 1
       and then Mask'Last = Work.NE
       and then Values'First = 1
       and then Values'Last = Work.NE;

   function Evaluate
     (P : Problem; Work : Workspace; Mask, Values : SAT.Assignment)
      return EUF.Result
   is (if Reusable (Work, Mask, Values)
       then
         Extend
           (P.Terms,
            P.Arguments,
            P.Atoms,
            Work.Mask,
            Work.Values,
            Work.Previous,
            Mask,
            Values)
       else Check (P.Terms, P.Arguments, P.Atoms, Mask, Values))
   with
     Pre  =>
       Ready (P, Work)
       and then Fits (P, P.NE)
       and then Mask'First = 1
       and then Mask'Last = P.NE
       and then Values'First = 1
       and then Values'Last = P.NE,
     Post =>
       Correct (P.Terms, P.Arguments, P.Atoms, Mask, Values, Evaluate'Result);

   procedure Justify
     (P            : Problem;
      L            : SAT.Literal_Array;
      E            : SAT.End_Array;
      Model        : SAT.Assignment;
      Full         : Boolean;
      Work         : Workspace;
      Mask, Values : SAT.Assignment;
      R            : EUF.Result)
   with
     Ghost,
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then SAT.Valid (Model'Last, L, E)
       and then Fits (P, Model'Last)
       and then Ready (P, Work)
       and then Mask'First = 1
       and then Mask'Last = P.NE
       and then (if Full then (for all B of Mask => B))
       and then Values'First = 1
       and then Values'Last = P.NE
       and then Values = Model (1 .. P.NE)
       and then R = Evaluate (P, Work, Mask, Values)
       and then Correct (P.Terms, P.Arguments, P.Atoms, Mask, Values, R),
     Post =>
       Rules.Valid_Answer (P, L, E, Model, Full, R.Consistent, R.Conflict)
   is
   begin
      if R.Consistent then
         if Full then
            Admit (P, Model, R.Classes);
         end if;
      elsif Rules.Has_Model (P, L, E, Model'Last) then
         declare
            Witness : constant SAT.Assignment :=
              Rules.Example (P, L, E, Model'Last);
            Q       : constant EUF.Result := Full_Check (P, Witness);
         begin
            if (for all I in R.Conflict'Range =>
                  (if R.Conflict (I) then Witness (I) = Model (I)))
            then
               pragma
                 Assert
                   (Realizes
                      (P.Terms,
                       P.Arguments,
                       P.Atoms,
                       All_Set (P),
                       Witness,
                       Q.Classes));
               pragma
                 Assert
                   (Realizes
                      (P.Terms,
                       P.Arguments,
                       P.Atoms,
                       R.Conflict,
                       Values,
                       Q.Classes));
               if Reusable (Work, Mask, Values) then
                  Extend_Completeness
                    (P.Terms,
                     P.Arguments,
                     P.Atoms,
                     Work.Mask,
                     Work.Values,
                     Work.Previous,
                     Mask,
                     Values,
                     Q.Classes);
               else
                  EUF.Completeness
                    (P.Terms, P.Arguments, P.Atoms, Mask, Values, Q.Classes);
               end if;
               pragma Assert (False);
            end if;
         end;
      end if;
   end Justify;

   procedure Probe
     (P            : Problem;
      L            : SAT.Literal_Array;
      E            : SAT.End_Array;
      Fixed, Model : SAT.Assignment;
      Full         : Boolean;
      Work         : in out Workspace;
      OK           : out Boolean;
      Core         : out SAT.Assignment)
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then SAT.Valid (Model'Last, L, E)
       and then Fits (P, Model'Last)
       and then Ready (P, Work)
       and then Fixed'First = 1
       and then Fixed'Last = Model'Last
       and then Core'First = 1
       and then Core'Last = P.NE,
     Post =>
       Ready (P, Work)
       and then Rules.Valid_Answer (P, L, E, Model, Full, OK, Core)
   is
      Mask   : constant SAT.Assignment (1 .. P.NE) :=
        (if Full then [others => True] else Fixed (1 .. P.NE));
      Values : constant SAT.Assignment := Model (1 .. P.NE);
      R      : constant EUF.Result := Evaluate (P, Work, Mask, Values);
   begin
      Justify (P, L, E, Model, Full, Work, Mask, Values, R);
      OK := R.Consistent;
      Core := R.Conflict;
      if OK then
         Work.Mask := Mask;
         Work.Values := Values;
         Work.Previous := R;
         Work.Present := True;
      end if;
   end Probe;

   package Engine is new Rules.Engine (Workspace, Atom_Count, Ready, Probe);

   function Empty (P : Problem) return Workspace
   is ((P.NT,
        P.NE,
        False,
        [others => False],
        [others => False],
        (P.NT, P.NE, False, [others => 1], [others => False])));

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
   is
      P    : constant Problem := Pack (Terms, Arguments, Atoms);
      Work : Workspace := Empty (P);
   begin
      Engine.Solve (P, Work, Literals, Ends, Result, Model, Incremental);
      if Result = SAT.Unsatisfiable then
         Classes := [others => 1];
      elsif Work.Present
        and then (for all I in Work.Mask'Range =>
                    Work.Mask (I) and (Work.Values (I) = Model (I)))
      then
         --  The last full probe already computed this partition.
         Classes := Work.Previous.Classes;
      else
         --  The engine contract permits any valid cache on return.
         Classes := Full_Check (P, Model).Classes;
      end if;
   end Solve;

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
   is
      P : constant Problem := Pack (Terms, Arguments, Atoms);
   begin
      if Result = SAT.Unsatisfiable then
         Engine.Check_Refutation
           (P,
            Empty (P),
            Literals,
            Ends,
            Model'Last,
            Extended,
            Bounds,
            Proof,
            Accepted);
         Classes := [others => 1];
      else
         declare
            R : constant EUF.Result := Full_Check (P, Model);
         begin
            Classes := R.Classes;
            Accepted :=
              R.Consistent and then SAT.Satisfies (Literals, Ends, Model);
         end;
      end if;
   end Validate;
end SMT.EUF.Solver;
