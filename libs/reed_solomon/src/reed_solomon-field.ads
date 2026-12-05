private package Reed_Solomon.Field
  with SPARK_Mode, Pure
is
   use type Byte;
   procedure Lemma_Linear (S : Shard_Id; X, Y : Byte)
   with Ghost, Post => Weight (S, X xor Y) = (Weight (S, X) xor Weight (S, Y));
   function Divide (I, J : Shard_Id; X : Byte) return Byte
   with
     Pre  => I /= J,
     Post => (Weight (I, Divide'Result) xor Weight (J, Divide'Result)) = X;
   procedure Lemma_Injective (I, J : Shard_Id; X, Y : Byte)
   with
     Ghost,
     Pre  =>
       I /= J
       and then (Weight (I, X) xor Weight (J, X))
                = (Weight (I, Y) xor Weight (J, Y)),
     Post => X = Y;
end Reed_Solomon.Field;
