with Spark_Regpat.Paths;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;

private package Spark_Regpat.Spans
  with Ghost => Static, SPARK_Mode, Preelaborate, Always_Terminates
is
   function Inside (R : Span; Lo, Hi : Natural) return Boolean
   is (R.Lo in Lo .. R.Hi and then R.Hi <= Hi);

   function Contained
     (V : Verdict; Lo, Hi : Natural; Count : Match_Count) return Boolean
   is (if V.Found
       then
         V.Last in Lo .. Hi
         and then (for all I in V.Captures'Range =>
                     V.Captures (I) = None
                     or else (I <= Count
                              and then Inside (V.Captures (I), Lo, V.Last)))
       else Same (V, Miss));

   procedure Trial
     (P : Pattern_Matcher; Data : String; W : Span; Base : Natural)
   with
     Pre  => Within (Data, W, Base),
     Post =>
       Contained
         (Solve (P, Data, W, Paths.Initial (P, Base)), Base, W.Hi, P.Count);
end Spark_Regpat.Spans;
