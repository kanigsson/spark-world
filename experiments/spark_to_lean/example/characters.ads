with SPARK.Big_Integers; use SPARK.Big_Integers;
with SPARK.Containers.Functional.Infinite_Sequences;

package Characters
  with SPARK_Mode
is
   package Text is new
     SPARK.Containers.Functional.Infinite_Sequences (Character);
   use Text;

   function Next (Offset : Big_Natural) return Big_Positive
   is (Offset + 1);

   function Read_Or
     (S : Sequence; Index : Big_Positive; Default : Character) return Character
   is (if Index <= Length (S) then Get (S, Index) else Default);

   procedure Lemma_Read
     (S : Sequence; Offset : Big_Natural; Default : Character)
   with
     Ghost,
     Global => null,
     Pre    => Offset < Length (S),
     Post   => Read_Or (S, Next (Offset), Default) = Get (S, Offset + 1);
end Characters;
