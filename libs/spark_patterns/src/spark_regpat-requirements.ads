with Spark_Regpat.Rules;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Selection; use Spark_Regpat.Selection;

private package Spark_Regpat.Requirements
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   function Bound (P : Pattern_Matcher; Data : String; W : Span) return Natural
   with
     Pre  => W.Hi <= Data'Length,
     Post =>
       (Static =>
          (for all J in Bound'Result .. Last_Start (Data, W) =>
             (if J >= W.Lo
              then
                Try_From (P, Data, W, J)
                = Model.All_Matches'[others => No_Match])));
   pragma Precondition (Static => Rules.Cut (P, 0, P.Used) = P.Used);
   --  The suffix analysis is needed only on selected paths through Run.
   pragma No_Inline (Bound);
end Spark_Regpat.Requirements;
