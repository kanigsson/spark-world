with SPARK.Big_Integers; use SPARK.Big_Integers;

package Offsets
  with SPARK_Mode
is
   function Shift (X, Delta_X : Big_Integer) return Big_Integer
   is (X + Delta_X);

   procedure Lemma_Distance (X, Y, Delta_X : Big_Integer)
   with
     Ghost,
     Global => null,
     Pre    => X <= Y,
     Post   => Shift (Y, Delta_X) - Shift (X, Delta_X) = abs (X - Y);
end Offsets;
