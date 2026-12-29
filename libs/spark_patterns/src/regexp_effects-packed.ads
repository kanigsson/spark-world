with Regexp_Positions;

--  Relate the pointwise algebra to the actual word operations at any
--  bit of any chunk. The executable code need not depend on this model.

package Regexp_Effects.Packed
  with SPARK_Mode, Pure
is
   package P renames Regexp_Positions;

   function Observe (X : P.Effect; J : P.Bit) return Effect
   is ((X.Nullable, X.First (J), X.Marked_Last, X.Targets (J)));

   procedure Lemma_Operations
     (X, Y : P.Effect; Q : Multiplier; Start : Boolean; J : P.Bit)
   with
     Global => null,
     Post   =>
       Observe (P.None, J) = None
       and Observe (P.Epsilon, J) = Epsilon
       and Observe (P.Choose (X, Y), J)
           = Choose (Observe (X, J), Observe (Y, J))
       and Observe (P.Join (X, Y), J) = Join (Observe (X, J), Observe (Y, J))
       and Observe (P.Multiply (X, Q), J) = Multiply (Observe (X, J), Q)
       and P.Eligible (X, Start) (J) = Eligible (Observe (X, J), Start)
       and P.Intersect (X.First, Y.First) (J)
           = Intersect (X.First (J), Y.First (J))
       and P.Final (X, Start) = Final (Observe (X, J), Start);
private
   procedure Lemma_Operations
     (X, Y : P.Effect; Q : Multiplier; Start : Boolean; J : P.Bit)
   is null;
end Regexp_Effects.Packed;
