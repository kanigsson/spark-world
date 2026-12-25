with Spark_Regpat.Selection; use Spark_Regpat.Selection;

private package Spark_Regpat.Scan
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   procedure Run
     (P          : Pattern_Matcher;
      Data       : String;
      Matches    : out Match_Array;
      Data_First : Integer;
      Data_Last  : Positive)
   with
     Global => null,
     Post   =>
       (Static =>
          (for all I in Matches'Range =>
             Matches (I) = Answer (P, Data, Data_First, Data_Last) (I)));
end Spark_Regpat.Scan;
