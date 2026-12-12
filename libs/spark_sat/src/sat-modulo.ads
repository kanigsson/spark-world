--  The theory specifies which total Boolean assignments can be realized.
--  Only the specification enumerates assignments.

generic
   type Problem (<>) is private;
   with function Fits (P : Problem; N : Natural) return Boolean;
   with function Admits (P : Problem; Model : Assignment) return Boolean;
   --  Connect pointwise equality of assignments to the theory
   --  predicate, even when its definition calls an opaque solver.
   with
     procedure Preserve (P : Problem; Source, Target : Assignment)
     with Ghost;
package SAT.Modulo with SPARK_Mode, Always_Terminates is
   function Solution
     (P : Problem; L : Literal_Array; E : End_Array; M : Assignment)
      return Boolean
   is (Satisfies (L, E, M) and then Admits (P, M))
   with
     Pre =>
       M'First = 1
       and then M'Last >= 0
       and then Valid (M'Last, L, E)
       and then Fits (P, M'Last);

   function Example
     (P         : Problem;
      Literals  : Literal_Array;
      Ends      : End_Array;
      Variables : Natural) return Assignment
   with
     Pre  => Valid (Variables, Literals, Ends) and then Fits (P, Variables),
     Post => Example'Result'First = 1 and then Example'Result'Last = Variables;

   function Has_Model
     (P : Problem; L : Literal_Array; E : End_Array; N : Natural)
      return Boolean
   is (Solution (P, L, E, Example (P, L, E, N)))
   with Ghost, Pre => Valid (N, L, E) and then Fits (P, N);

   procedure Completeness
     (P         : Problem;
      Literals  : Literal_Array;
      Ends      : End_Array;
      Candidate : Assignment)
   with
     Ghost,
     Pre  =>
       Candidate'First = 1
       and then Candidate'Last >= 0
       and then Valid (Candidate'Last, Literals, Ends)
       and then Fits (P, Candidate'Last)
       and then Solution (P, Literals, Ends, Candidate),
     Post => Has_Model (P, Literals, Ends, Candidate'Last);

   function Correct
     (P      : Problem;
      L      : Literal_Array;
      E      : End_Array;
      Result : Verdict;
      M      : Assignment) return Boolean
   is (if Result = Satisfiable
       then Solution (P, L, E, M)
       else not Has_Model (P, L, E, M'Last))
   with
     Ghost,
     Pre =>
       M'First = 1
       and then M'Last >= 0
       and then Valid (M'Last, L, E)
       and then Fits (P, M'Last);
   --  A conflict blocks the proposed values on Core. To preserve
   --  completeness it must leave the specification's witness intact.
   function Valid_Answer
     (P        : Problem;
      L        : Literal_Array;
      E        : End_Array;
      Model    : Assignment;
      Full, OK : Boolean;
      Core     : Assignment) return Boolean
   is (if OK
       then (if Full then Admits (P, Model))
       elsif Has_Model (P, L, E, Model'Last)
       then
         (for some V in Core'Range =>
            Core (V) and then Example (P, L, E, Model'Last) (V) /= Model (V))
       else True)
   with
     Ghost,
     Pre =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid (Model'Last, L, E)
       and then Fits (P, Model'Last)
       and then Core'First = 1
       and then Core'Last <= Model'Last;
end SAT.Modulo;
