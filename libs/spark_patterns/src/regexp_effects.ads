with Regexp_Syntax; use Regexp_Syntax;

--  Observe a fragment at one output position, for a fixed active set.
--  Nullable and Marked_Last are independent of the output position.
--  First and Targets are membership tests at that position.

package Regexp_Effects
  with SPARK_Mode, Pure, Ghost => Static
is
   type Effect is record
      Nullable    : Boolean;
      First       : Boolean;
      Marked_Last : Boolean;
      Targets     : Boolean;
   end record;

   function None return Effect
   is ((False, False, False, False));

   function Epsilon return Effect
   is ((True, False, False, False));

   --  Here compares the leaf's position to the output position.
   --  Active tests the leaf's own position in the incoming frontier.
   function Leaf (Here, Active : Boolean) return Effect
   is ((False, Here, Active, False));

   function Choose (X, Y : Effect) return Effect
   is ((X.Nullable or Y.Nullable,
        X.First or Y.First,
        X.Marked_Last or Y.Marked_Last,
        X.Targets or Y.Targets));

   function Join (X, Y : Effect) return Effect
   is ((X.Nullable and Y.Nullable,
        X.First or (X.Nullable and Y.First),
        Y.Marked_Last or (Y.Nullable and X.Marked_Last),
        X.Targets or Y.Targets or (X.Marked_Last and Y.First)));

   function Multiply (X : Effect; Q : Multiplier) return Effect
   is ((X
        with delta
          Nullable => X.Nullable or Q = Star or Q = Maybe,
          Targets  =>
            X.Targets
            or (X.Marked_Last and X.First and (Q = Star or Q = Plus))));

   function Eligible (E : Effect; Start : Boolean) return Boolean
   is (E.Targets or (Start and E.First));

   function Intersect (X, Y : Boolean) return Boolean
   is (X and Y);

   function Final (E : Effect; Start : Boolean) return Boolean
   is (E.Marked_Last or (Start and E.Nullable));
end Regexp_Effects;
