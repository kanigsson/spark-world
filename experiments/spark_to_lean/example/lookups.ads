with SPARK.Big_Integers; use SPARK.Big_Integers;
with SPARK.Containers.Functional.Infinite_Sequences;

package Lookups
  with SPARK_Mode
is
   package Bits is new
     SPARK.Containers.Functional.Infinite_Sequences (Boolean);
   use Bits;

   function Read_Or (S : Sequence; I : Big_Integer; D : Boolean) return Boolean
   is (if I >= 1 and then I <= Length (S) then Get (S, I) else D);

   procedure Lemma_Read (S : Sequence; I : Big_Integer; D : Boolean)
   with
     Ghost,
     Global => null,
     Pre    => I >= 1 and then I <= Length (S),
     Post   => Read_Or (S, I, D) = Get (S, I);
end Lookups;
