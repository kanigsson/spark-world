with SPARK.Big_Integers; use SPARK.Big_Integers;
with SPARK.Containers.Functional.Infinite_Sequences;

package Recursion
  with SPARK_Mode
is
   package Bits is new
     SPARK.Containers.Functional.Infinite_Sequences (Boolean);
   use Bits;

   --  Invalid prefix lengths return False.
   function Any_Set (S : Sequence; N : Big_Integer) return Boolean
   is (N > 0
       and then N <= Length (S)
       and then (Get (S, N) or else Any_Set (S, N - 1)))
   with Subprogram_Variant => (Decreases => Max (N, 0));

   type Byte is mod 256;

   function Remaining (X : Byte) return Big_Integer
   is (if X = 255 then Big_Integer'(0) else Remaining (X + 1) + 1)
   with Subprogram_Variant => (Increases => X);
end Recursion;
