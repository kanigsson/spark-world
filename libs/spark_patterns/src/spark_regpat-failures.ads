with Spark_Regpat.Paths;       use Spark_Regpat.Paths;
with Spark_Regpat.Atoms;       use Spark_Regpat.Atoms;
with Spark_Regpat.Independent; use Spark_Regpat.Independent;

private package Spark_Regpat.Failures
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   --  Retain one run of unsuccessful preferred branches. This table
   --  belongs to a single search, on a single subject and window.
   type Mode is (Cold, Disabled, Active);
   type Cache is record
      Status : Mode := Cold;
      Key    : Point;
      Depth  : Address := 0;
      Lo, Hi : Natural := 0;
      Step   : Positive := 1;
   end record;

   function Sound
     (P : Pattern_Matcher; Data : String; W : Span; C : Cache) return Boolean
   with Ghost => Static, Post => (if C.Status = Cold then Sound'Result);

   function Known (W : Span; C : Cache; S : State) return Boolean
   with Inline;
   procedure Justify
     (P : Pattern_Matcher; Data : String; W : Span; C : Cache; S : State)
   with
     Ghost => Static,
     Pre   => Sound (P, Data, W, C) and then Known (W, C, S),
     Post  => Failed (P, Data, W, S);

   procedure Remember
     (P    : Pattern_Matcher;
      Data : String;
      W    : Span;
      C    : in out Cache;
      S    : State)
   with
     Pre  => (Static => Sound (P, Data, W, C) and then Failed (P, Data, W, S)),
     Post => (Static => Sound (P, Data, W, C));
end Spark_Regpat.Failures;
