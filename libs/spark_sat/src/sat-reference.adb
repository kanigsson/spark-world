package body SAT.Reference
  with SPARK_Mode
is
   procedure Solve
     (Literals : Literal_Array;
      Ends     : End_Array;
      Result   : out Verdict;
      Model    : out Assignment) is
   begin
      Model := Example (Literals, Ends, Model'Last);
      Result :=
        (if Satisfies (Literals, Ends, Model)
         then Satisfiable
         else Unsatisfiable);
   end Solve;
end SAT.Reference;
