package Roaring.Reference
  with SPARK_Mode
is
   function Updated
     (S : Sets.Set; V : Value; Present : Boolean) return Sets.Set
   with
     Post =>
       (for all X in Value =>
          Sets.Contains (Updated'Result, X)
          = (if X = V then Present else Sets.Contains (S, X)));

   function Combine (Left, Right : Sets.Set; Op : Operation) return Sets.Set
   with
     Post =>
       (for all V in Value =>
          Sets.Contains (Combine'Result, V)
          = Apply (Op, Sets.Contains (Left, V), Sets.Contains (Right, V)));
end Roaring.Reference;
