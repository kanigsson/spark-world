--  Buffer size independence. Only the bytes of the program and its
--  compile-time options can affect the ordered answer.
with Spark_Regpat.Compiler;
with Spark_Regpat.Selection;

private package Spark_Regpat.Equivalence
  with SPARK_Mode, Preelaborate, Ghost => Static, Always_Terminates
is
   procedure Lemma_Answer
     (L, R       : Pattern_Matcher;
      Data       : String;
      Data_First : Integer;
      Data_Last  : Positive)
   with
     Pre  => Compiler.Equivalent (L, R),
     Post =>
       Selection.Answer (L, Data, Data_First, Data_Last)
       = Selection.Answer (R, Data, Data_First, Data_Last);
end Spark_Regpat.Equivalence;
