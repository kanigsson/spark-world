with SAT;

package SMT.EUF
  with SPARK_Mode, Always_Terminates
is
   --  Ground applications in topological order, including constants
   --  as zero-argument applications. Last counts all arguments through
   --  this term. The caller assigns one symbol per operator signature.
   type Term is record
      Symbol : Positive;
      Last   : Natural;
   end record;
   type Term_Array is array (Positive range <>) of Term;
   type Argument_Array is array (Positive range <>) of Positive;

   --  The SAT variable for Atoms (I) is I. True denotes equality.
   type Atom is record
      Left, Right : Positive;
   end record;
   type Atom_Array is array (Positive range <>) of Atom;
   type Partition is array (Positive range <>) of Positive;

   function Base (Terms : Term_Array; I : Positive) return Natural
   is (if I = 1 then 0 else Terms (I - 1).Last)
   with Pre => Terms'First = 1 and then I <= Terms'Last;

   function DAG (Terms : Term_Array; Arguments : Argument_Array) return Boolean
   is (Terms'First = 1
       and then Terms'Last in 0 .. SAT.Max_Variables
       and then Arguments'First = 1
       and then Arguments'Last in 0 .. SAT.Max_Literals
       and then (for all I in Terms'Range =>
                   Terms (I).Last <= Arguments'Last
                   and (if I > 1 then Terms (I - 1).Last <= Terms (I).Last))
       and then (if Terms'Last = 0
                 then Arguments'Last = 0
                 else Terms (Terms'Last).Last = Arguments'Last)
       and then (for all I in Terms'Range =>
                   (for all K in Base (Terms, I) + 1 .. Terms (I).Last =>
                      Arguments (K) < I)));

   function Valid
     (Terms : Term_Array; Arguments : Argument_Array; Atoms : Atom_Array)
      return Boolean
   is (DAG (Terms, Arguments)
       and then Atoms'First = 1
       and then Atoms'Last in 0 .. SAT.Max_Variables
       and then (for all A of Atoms =>
                   A.Left <= Terms'Last and A.Right <= Terms'Last));

   function Same_Application
     (Terms     : Term_Array;
      Arguments : Argument_Array;
      Classes   : Partition;
      I, J      : Positive) return Boolean
   is (Terms (I).Symbol = Terms (J).Symbol
       and then Terms (I).Last - Base (Terms, I)
                = Terms (J).Last - Base (Terms, J)
       and then (for all K in Base (Terms, I) + 1 .. Terms (I).Last =>
                   Classes (Arguments (K))
                   = Classes
                       (Arguments (Base (Terms, J) + (K - Base (Terms, I))))))
   with
     Pre =>
       DAG (Terms, Arguments)
       and then Classes'First = 1
       and then Classes'Last = Terms'Last
       and then I <= Terms'Last
       and then J <= Terms'Last;

   function Congruent
     (Terms : Term_Array; Arguments : Argument_Array; Classes : Partition)
      return Boolean
   is (for all J in Terms'Range =>
         (for all I in 1 .. J - 1 =>
            (if Same_Application (Terms, Arguments, Classes, I, J)
             then Classes (I) = Classes (J))))
   with
     Pre =>
       DAG (Terms, Arguments)
       and then Classes'First = 1
       and then Classes'Last = Terms'Last;

   --  Only equality of labels matters. No normalization is required.
   function Realizes
     (Terms        : Term_Array;
      Arguments    : Argument_Array;
      Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment;
      Classes      : Partition) return Boolean
   is (Congruent (Terms, Arguments, Classes)
       and then (for all I in Atoms'Range =>
                   (if Fixed (I)
                    then
                      (Classes (Atoms (I).Left) = Classes (Atoms (I).Right))
                      = Model (I))))
   with
     Pre =>
       Valid (Terms, Arguments, Atoms)
       and then Fixed'First = 1
       and then Fixed'Last >= Atoms'Last
       and then Model'First = 1
       and then Model'Last >= Atoms'Last
       and then Classes'First = 1
       and then Classes'Last = Terms'Last;

   type Result (Term_Count, Atom_Count : Natural) is record
      Consistent : Boolean;
      Classes    : Partition (1 .. Term_Count);
      Conflict   : SAT.Assignment (1 .. Atom_Count);
   end record;

   --  Every pair identified by P must also be identified by Q.
   function Refines (P, Q : Partition) return Boolean
   is (for all I in P'Range =>
         (for all J in P'Range => (if P (I) = P (J) then Q (I) = Q (J))))
   with Ghost, Pre => P'First = Q'First and then P'Last = Q'Last;

   --  Each merge must follow from the asserted equations and congruence.
   --  Respects below transfers this property to any proposed model.
   function Necessary
     (Terms        : Term_Array;
      Arguments    : Argument_Array;
      Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment;
      Classes      : Partition) return Boolean
   with
     Ghost,
     Pre =>
       Valid (Terms, Arguments, Atoms)
       and then Fixed'First = 1
       and then Fixed'Last >= Atoms'Last
       and then Model'First = 1
       and then Model'Last >= Atoms'Last
       and then Classes'First = 1
       and then Classes'Last = Terms'Last;

   function Correct
     (Terms        : Term_Array;
      Arguments    : Argument_Array;
      Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment;
      R            : Result) return Boolean
   is (Valid (Terms, Arguments, Atoms)
       and then Fixed'First = 1
       and then Fixed'Last >= Atoms'Last
       and then Model'First = 1
       and then Model'Last >= Atoms'Last
       and then R.Term_Count = Terms'Last
       and then R.Atom_Count = Atoms'Last
       and then (for all V of R.Classes => V <= Terms'Last)
       and then Necessary (Terms, Arguments, Atoms, Fixed, Model, R.Classes)
       and then (for all I in Atoms'Range =>
                   (if R.Conflict (I) then Fixed (I) and not R.Consistent))
       and then (if R.Consistent
                 then
                   Realizes (Terms, Arguments, Atoms, Fixed, Model, R.Classes)
                 else
                   (for all I in Atoms'Range =>
                      (if Fixed (I) and Model (I) then R.Conflict (I)))
                   and then (for some I in Atoms'Range =>
                               R.Conflict (I)
                               and not Model (I)
                               and R.Classes (Atoms (I).Left)
                                   = R.Classes (Atoms (I).Right))))
   with Ghost;

   function Certified
     (Terms        : Term_Array;
      Arguments    : Argument_Array;
      Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment;
      Previous     : Result) return Boolean
   is (Previous.Consistent
       and then Correct (Terms, Arguments, Atoms, Fixed, Model, Previous))
   with Ghost;

   --  Boolean auxiliaries and values at unassigned atoms may change.
   function Extends
     (Atoms : Atom_Array; Old_Fixed, Old_Model, Fixed, Model : SAT.Assignment)
      return Boolean
   is (Atoms'First = 1
       and then Atoms'Last >= 0
       and then Old_Fixed'First = 1
       and then Old_Fixed'Last >= Atoms'Last
       and then Old_Model'First = 1
       and then Old_Model'Last >= Atoms'Last
       and then Fixed'First = 1
       and then Fixed'Last >= Atoms'Last
       and then Model'First = 1
       and then Model'Last >= Atoms'Last
       and then (for all I in Atoms'Range =>
                   (if Old_Fixed (I)
                    then Fixed (I) and (Model (I) = Old_Model (I)))))
   with Ghost;

   --  Model (I) only constrains the partition when Fixed (I) is true.
   --  Both arrays may have extra Boolean entries following the atoms.
   --  Conflict is empty on success. On failure it marks the asserted
   --  equations and one violated disequality, without minimization.
   function Check
     (Terms        : Term_Array;
      Arguments    : Argument_Array;
      Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment) return Result
   with
     Pre  =>
       Valid (Terms, Arguments, Atoms)
       and then Fixed'First = 1
       and then Fixed'Last >= Atoms'Last
       and then Model'First = 1
       and then Model'Last >= Atoms'Last,
     Post => Correct (Terms, Arguments, Atoms, Fixed, Model, Check'Result);

   --  Reuse the previous closure for a stronger partial assignment.
   function Extend
     (Terms                : Term_Array;
      Arguments            : Argument_Array;
      Atoms                : Atom_Array;
      Old_Fixed, Old_Model : SAT.Assignment;
      Previous             : Result;
      Fixed, Model         : SAT.Assignment) return Result
   with
     Pre  =>
       Certified (Terms, Arguments, Atoms, Old_Fixed, Old_Model, Previous)
       and then Extends (Atoms, Old_Fixed, Old_Model, Fixed, Model),
     Post =>
       Correct (Terms, Arguments, Atoms, Fixed, Model, Extend'Result)
       and then Refines (Previous.Classes, Extend'Result.Classes);

   procedure Respects
     (Terms        : Term_Array;
      Arguments    : Argument_Array;
      Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment;
      Previous     : Result;
      Candidate    : Partition)
   with
     Ghost,
     Pre  =>
       Certified (Terms, Arguments, Atoms, Fixed, Model, Previous)
       and then Candidate'First = 1
       and then Candidate'Last = Terms'Last
       and then Realizes (Terms, Arguments, Atoms, Fixed, Model, Candidate),
     Post => Refines (Previous.Classes, Candidate);

   --  The reported conflict alone rules out any proposed partition.
   procedure Completeness
     (Terms        : Term_Array;
      Arguments    : Argument_Array;
      Atoms        : Atom_Array;
      Fixed, Model : SAT.Assignment;
      Candidate    : Partition)
   with
     Ghost,
     Pre  =>
       Valid (Terms, Arguments, Atoms)
       and then Fixed'First = 1
       and then Fixed'Last >= Atoms'Last
       and then Model'First = 1
       and then Model'Last >= Atoms'Last
       and then Candidate'First = 1
       and then Candidate'Last = Terms'Last,
     Post =>
       (declare
          R : constant Result := Check (Terms, Arguments, Atoms, Fixed, Model);
        begin
          (if not R.Consistent
           then
             not Realizes
                   (Terms, Arguments, Atoms, R.Conflict, Model, Candidate)));

   procedure Extend_Completeness
     (Terms                : Term_Array;
      Arguments            : Argument_Array;
      Atoms                : Atom_Array;
      Old_Fixed, Old_Model : SAT.Assignment;
      Previous             : Result;
      Fixed, Model         : SAT.Assignment;
      Candidate            : Partition)
   with
     Ghost,
     Pre  =>
       Certified (Terms, Arguments, Atoms, Old_Fixed, Old_Model, Previous)
       and then Extends (Atoms, Old_Fixed, Old_Model, Fixed, Model)
       and then Candidate'First = 1
       and then Candidate'Last = Terms'Last,
     Post =>
       (declare
          R : constant Result :=
            Extend
              (Terms,
               Arguments,
               Atoms,
               Old_Fixed,
               Old_Model,
               Previous,
               Fixed,
               Model);
        begin
          (if not R.Consistent
           then
             not Realizes
                   (Terms, Arguments, Atoms, R.Conflict, Model, Candidate)));
end SMT.EUF;
