with SPARK.Big_Integers; use SPARK.Big_Integers;
with SPARK.Containers.Functional.Infinite_Sequences;

package Histories
  with SPARK_Mode
is
   package Bits is new
     SPARK.Containers.Functional.Infinite_Sequences
       (Boolean,
        Use_Logical_Equality => True);
   use Bits;

   function Record_Bit (S : Sequence; B : Boolean) return Sequence
   is (Add (S, B));

   procedure Lemma_Append (S : Sequence; B : Boolean)
   with
     Ghost,
     Global => null,
     Post   =>
       Length (Record_Bit (S, B)) = Length (S) + 1
       and then Record_Bit (S, B) /= Empty_Sequence;
end Histories;
