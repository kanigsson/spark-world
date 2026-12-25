with Regpat_Syntax;          use Regpat_Syntax;
with Spark_Regpat.Codec;
with Spark_Regpat.Paths;     use Spark_Regpat.Paths;
with Spark_Regpat.Atoms;     use Spark_Regpat.Atoms;
with Spark_Regpat.Rules;     use Spark_Regpat.Rules;
with Spark_Regpat.Order;     use Spark_Regpat.Order;
with Spark_Regpat.Semantics; use Spark_Regpat.Semantics;

private package Spark_Regpat.Independent
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   --  A conservative check. Reading a reference tag inside a bitmap
   --  or a numeric operand can only disable the optimization.
   function No_References (P : Pattern_Matcher) return Boolean
   with
     Post =>
       (Static =>
          (if No_References'Result
           then
             (for all PC in Address =>
                Codec.Decode (P.Code, PC).Op /= Reference)));

   function Forked
     (P : Pattern_Matcher; Data : String; W : Span; S : State) return Boolean
   is (Valid (Data, W, S) and then Expand (P, Data, W, S).Kind = Fork)
   with Ghost => Static;

   function Left
     (P : Pattern_Matcher; Data : String; W : Span; S : State) return Verdict
   is (Solve (P, Data, W, Child (S, Expand (P, Data, W, S).First)))
   with Ghost => Static, Pre => Forked (P, Data, W, S);

   function Failed
     (P : Pattern_Matcher; Data : String; W : Span; S : State) return Boolean
   is (Forked (P, Data, W, S) and then not Left (P, Data, W, S).Found)
   with Ghost => Static;

   --  In the absence of backreferences, failure is independent of
   --  previous captures and inactive frames. A *successful* match
   --  would have to keep its own captures.
   procedure Transfer
     (P : Pattern_Matcher; Data : String; W : Span; L, R : State)
   with
     Ghost => Static,
     Pre   =>
       Failed (P, Data, W, L)
       and then No_References (P)
       and then L.Top = 0
       and then R.Top = 0
       and then L.Depth = R.Depth
       and then L.Here = R.Here,
     Post  => Failed (P, Data, W, R);
end Spark_Regpat.Independent;
