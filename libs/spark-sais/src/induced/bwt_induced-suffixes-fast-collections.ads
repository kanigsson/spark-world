with BWT_Induced.Suffixes.Fast.Finite;

private package BWT_Induced.Suffixes.Fast.Collections
  with SPARK_Mode
is
   function Construct
     (S : String; Stops : Boundaries; Docs : Positive) return Positions
   with
     Pre  =>
       Supported (S, Stops)
       and then Stops'Length > 0
       and then Docs = Finite.Ends_Through (Stops, Stops'Length),
     Post => Is_Suffix_Array (S, Stops, Construct'Result);
end BWT_Induced.Suffixes.Fast.Collections;
