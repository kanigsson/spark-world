package SAT
  with SPARK_Mode, Always_Terminates
is
   Max_Variables, Max_Literals, Max_Clauses : constant := 2**24 - 1;
   subtype Variable is Positive range 1 .. Max_Variables;
   subtype Literal is Integer range -Max_Variables .. Max_Variables
   with Static_Predicate => Literal /= 0;
   type Literal_Array is array (Positive range <>) of Literal;
   type End_Array is array (Positive range <>) of Natural;
   type Assignment is array (Positive range <>) of Boolean;
   type Verdict is (Satisfiable, Unsatisfiable);

   --  Ends (C) is the total number of literals through clause C.
   function Valid
     (Variables : Natural; Literals : Literal_Array; Ends : End_Array)
      return Boolean
   is (Variables <= Max_Variables
       and then Literals'First = 1
       and then Literals'Last <= Max_Literals
       and then Ends'First = 1
       and then Ends'Last in 0 .. Max_Clauses
       and then (for all L of Literals => abs L <= Variables)
       and then (for all C in Ends'Range =>
                   Ends (C) <= Literals'Last
                   and (if C > 1 then Ends (C - 1) <= Ends (C)))
       and then (if Ends'Last = 0
                 then Literals'Last = 0
                 else Ends (Ends'Last) = Literals'Last));

   function Start (Ends : End_Array; C : Positive) return Positive
   is (if C = 1 then 1 else Ends (C - 1) + 1)
   with
     Pre =>
       Ends'First = 1
       and then C <= Ends'Last
       and then (C = 1 or else Ends (C - 1) < Natural'Last);

   function Holds (L : Literal; Model : Assignment) return Boolean
   is (Model (abs L) = (L > 0))
   with Pre => abs L in Model'Range;

   function Satisfies
     (Literals : Literal_Array; Ends : End_Array; Model : Assignment)
      return Boolean
   is (for all C in Ends'Range =>
         (for some I in Start (Ends, C) .. Ends (C) =>
            Holds (Literals (I), Model)))
   with
     Pre =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid (Model'Last, Literals, Ends);

   --  Exhaustive search selects one model, if any. Completeness below
   --  lets a client rule out *any* proposed solution after UNSAT.
   function Example
     (Literals : Literal_Array; Ends : End_Array; Variables : Natural)
      return Assignment
   with
     Pre  => Valid (Variables, Literals, Ends),
     Post => Example'Result'First = 1 and Example'Result'Last = Variables;

   function Has_Model
     (Literals : Literal_Array; Ends : End_Array; Variables : Natural)
      return Boolean
   is (Satisfies (Literals, Ends, Example (Literals, Ends, Variables)))
   with Ghost, Pre => Valid (Variables, Literals, Ends);

   procedure Completeness
     (Literals : Literal_Array; Ends : End_Array; Candidate : Assignment)
   with
     Ghost,
     Pre  =>
       Candidate'First = 1
       and then Candidate'Last >= 0
       and then Valid (Candidate'Last, Literals, Ends)
       and then Satisfies (Literals, Ends, Candidate),
     Post => Has_Model (Literals, Ends, Candidate'Last);

   function Correct
     (Literals : Literal_Array;
      Ends     : End_Array;
      Result   : Verdict;
      Model    : Assignment) return Boolean
   is (if Result = Satisfiable
       then Satisfies (Literals, Ends, Model)
       else not Has_Model (Literals, Ends, Model'Last))
   with
     Ghost,
     Pre =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid (Model'Last, Literals, Ends);
   procedure Solve
     (Literals : Literal_Array;
      Ends     : End_Array;
      Result   : out Verdict;
      Model    : out Assignment)
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid (Model'Last, Literals, Ends),
     Post => Correct (Literals, Ends, Result, Model);
end SAT;
