with Spark_Regpat.Paths; use Spark_Regpat.Paths;
with Spark_Regpat.Atoms; use Spark_Regpat.Atoms;
with Spark_Regpat.Rules; use Spark_Regpat.Rules;
with Spark_Regpat.Order; use Spark_Regpat.Order;

private package Spark_Regpat.Semantics
  with SPARK_Mode, Ghost => Static, Preelaborate, Always_Terminates
is
   type Verdict is record
      Found    : Boolean;
      Last     : Natural;
      Captures : Registers (1 .. Max_Paren_Count);
   end record;
   Miss : constant Verdict := (False, 0, [others => (1, 0)]);
   function Success (S : State) return Verdict
   is ((True, S.Here.Pos, [for I in 1 .. Max_Paren_Count => Saved (S, I)]));

   function Prefer (A, B : Verdict) return Verdict
   is (if A.Found then A else B);
   function Same (L, R : Verdict) return Boolean
   with Annotate => (GNATprove, Logical_Equal);

   function Valid (Data : String; W : Span; S : State) return Boolean
   is (Ready (S) and Within (Data, W, S.Here.Pos));

   --  The ordered denotation. Each subtree includes its continuation,
   --  so a locally successful group can still be retried. A Fork starts
   --  both children from the original S, even for the capture registers.
   function Solve
     (P : Pattern_Matcher; Data : String; W : Span; S : State) return Verdict
   is (declare
         E : constant Edges := Expand (P, Data, W, S);
       begin
         (case E.Kind is
            when Reject => Miss,
            when Hit    => Success (S),
            when Single => Solve (P, Data, W, Child (S, E.First)),
            when Fork   =>
              Prefer
                (Solve (P, Data, W, Child (S, E.First)),
                 Solve (P, Data, W, Child (S, E.Second)))))
   with
     Pre                => Valid (Data, W, S),
     Subprogram_Variant => (Decreases => Rank (S)),
     Post               =>
       (if not Solve'Result.Found then Same (Solve'Result, Miss));

   --  Any node satisfying the ordered rules yields exactly this answer.
   --  In particular, the equations determine all observable edges of
   --  Expand, independently of the contents of ignored record fields.
   function Follows
     (P : Pattern_Matcher; Data : String; W : Span; S : State; E : Edges)
      return Boolean
   is (case S.Here.Kind is
         when Branch => Branch_Rule (P, S, E),
         when Chain  => Chain_Rule (P, Data, W, S, E),
         when Group  => Group_Rule (S, E),
         when Probe  => Probe_Rule (S.Here, W, E))
   with Pre => Valid (Data, W, S);

   procedure Lemma_Node
     (P : Pattern_Matcher; Data : String; W : Span; S : State; E : Edges)
   with
     Pre  => Valid (Data, W, S) and then Follows (P, Data, W, S, E),
     Post =>
       Legal (S, W, E)
       and then Same
                  (Solve (P, Data, W, S),
                   (case E.Kind is
                      when Reject => Miss,
                      when Hit    => Success (S),
                      when Single => Solve (P, Data, W, Child (S, E.First)),
                      when Fork   =>
                        Prefer
                          (Solve (P, Data, W, Child (S, E.First)),
                           Solve (P, Data, W, Child (S, E.Second)))));

   procedure Associate (A, B, C : Verdict)
   with Post => Same (Prefer (Prefer (A, B), C), Prefer (A, Prefer (B, C)));
end Spark_Regpat.Semantics;
