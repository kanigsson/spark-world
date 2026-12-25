with Spark_Regpat.Paths;     use Spark_Regpat.Paths;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;

private package Spark_Regpat.Search
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   --  No recursive matching at run time. A successful return leaves
   --  the accepting position and the final captures in S.
   procedure Execute
     (P     : Pattern_Matcher;
      Data  : String;
      W     : Span;
      S     : in out State;
      Found : out Boolean)
   with
     Global => null,
     Pre    => Ready (S) and Within (Data, W, S.Here.Pos),
     Post   => Ready (S);
   pragma
     Postcondition
       (Static =>
          Same
            (Solve (P, Data, W, S'Old),
             (if Found then Success (S) else Miss)));
end Spark_Regpat.Search;
