private package SAT.Engine
  with SPARK_Mode, Always_Terminates
is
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
end SAT.Engine;
