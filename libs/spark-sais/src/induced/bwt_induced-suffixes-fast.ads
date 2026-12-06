private package BWT_Induced.Suffixes.Fast
  with SPARK_Mode
is
   function Construct (S : String; Stops : Boundaries) return Positions
   with
     Pre  => Supported (S, Stops),
     Post => Is_Suffix_Array (S, Stops, Construct'Result);
   procedure Construct_Into
     (S : String; Work : in out Workspace; Result : out Positions)
   with
     Global => null,
     Pre    =>
       Supported (S, No_Boundaries)
       and then S'Length <= Capacity (Work)
       and then Result'First = 1
       and then Result'Length = S'Length,
     Post   =>
       Capacity (Work) = Capacity (Work)'Old
       and then Is_Suffix_Array (S, No_Boundaries, Result);
private
   type Channel_Values is
     array (Natural range <>, Boolean range <>) of Integer;
   type Bucket_Values is array (Natural range <>) of Integer;
   subtype Slots is Integer_Slots;
end BWT_Induced.Suffixes.Fast;
