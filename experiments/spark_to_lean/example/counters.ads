package Counters
  with SPARK_Mode
is
   type Byte is mod 2**8;

   function Next (X : Byte) return Byte
   is (X + 1);

   procedure Lemma_Wrap (X : Byte)
   with Ghost, Global => null, Post => (Next (X) = 0) = (X = 255);
end Counters;
