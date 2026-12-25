with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Prefixes;  use Spark_Regpat.Prefixes;
with Spark_Regpat.Selection; use Spark_Regpat.Selection;
with Spark_Regpat.Codec;

private package Spark_Regpat.Literals
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   function Prefix (P : Pattern_Matcher; N : Address) return Boolean
   is (N <= P.Used
       and then (for all I in 1 .. N => Codec.Read (P.Code, I) >= 32))
   with Ghost => Static;

   function Length (P : Pattern_Matcher) return Address
   with Inline, Post => (Static => Prefix (P, Length'Result));

   --  The initial byte is already a candidate. A second filter near
   --  the end of the run is useful for strings with many shared prefixes.
   function Seek
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      Base : Natural;
      N    : Positive) return Natural
   with
     Inline,
     Pre  =>
       Within (Data, W, Base)
       and then Base <= Last_Start (Data, W)
       and then N <= P.Used
       and then not Caseless (P.Flags),
     Post => Seek'Result in Base .. Last_Start (Data, W) + 1;
   pragma Precondition (Static => Straight (P) and then Prefix (P, N));
   pragma
     Postcondition
       (Static =>
          Try_From (P, Data, W, Base) = Try_From (P, Data, W, Seek'Result));
end Spark_Regpat.Literals;
