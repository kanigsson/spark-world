private package BWT_Induced.Suffixes.Fast
  with SPARK_Mode
is
   function Construct (S : String; Stops : Boundaries) return Positions
   with
     Pre  => Supported (S, Stops),
     Post => Is_Suffix_Array (S, Stops, Construct'Result);
private
   type Channel_Values is
     array (Natural range <>, Boolean range <>) of Integer;
   type Bucket_Values is array (Natural range <>) of Integer;
   type Slots is array (Positive range <>) of Integer;
end BWT_Induced.Suffixes.Fast;
