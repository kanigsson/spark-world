with SPARK.Containers.Functional.Infinite_Sequences;

package Indices
  with SPARK_Mode
is
   package Bits is new
     SPARK.Containers.Functional.Infinite_Sequences (Boolean);
   use Bits;

   function Any_Set (S : Sequence) return Boolean
   is (for some I in S => Get (S, I));

   procedure Lemma_Clear (S : Sequence)
   with
     Ghost,
     Global => null,
     Pre    => not Any_Set (S),
     Post   => (for all I in S => not Get (S, I));
end Indices;
