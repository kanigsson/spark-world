--  Reverse unit propagation (the positive-hint fragment of LRAT).

package SAT.Proofs
  with SPARK_Mode, Always_Terminates
is
   --  Number additions consecutively after the original clauses.
   --  Last (I) is the cumulative number of hints through addition I.
   type Certificate (Size, Steps, Count : Natural) is record
      Literals : Literal_Array (1 .. Size);
      Ends     : End_Array (1 .. Steps);
      Hints    : End_Array (1 .. Count);
      Last     : End_Array (1 .. Steps);
   end record;

   function Refuted
     (L : Literal_Array; E : End_Array; N : Natural; Proof : Certificate)
      return Boolean
   with
     Pre  => Valid (N, L, E),
     Post => (if Refuted'Result then not Has_Model (L, E, N));

   --  The verdict is a claim. False means unknown for either claim.
   function Accepted
     (L     : Literal_Array;
      E     : End_Array;
      Claim : Verdict;
      Model : Assignment;
      Proof : Certificate) return Boolean
   is (if Claim = Satisfiable
       then Satisfies (L, E, Model)
       else Refuted (L, E, Model'Last, Proof))
   with
     Pre  =>
       Model'First = 1
       and then Model'Last >= 0
       and then Valid (Model'Last, L, E),
     Post => (if Accepted'Result then Correct (L, E, Claim, Model));
end SAT.Proofs;
