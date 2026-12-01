private package BWT_Induced.Suffixes.Fast
  with SPARK_Mode
is
   function Construct (S : String; Stops : Boundaries) return Positions
   with Pre => Supported (S, Stops);
end BWT_Induced.Suffixes.Fast;
