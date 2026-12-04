package body BWT_Induced.Suffixes.Fast.Tags
  with SPARK_Mode
is
   type Bits is mod 2**32;

   function Store (P : Position; Skip : Boolean) return Row
   is (Integer (Bits (P) or (Bits (Boolean'Pos (Skip)) * Flag)));

   function Toggle (V : Row) return Row
   is (Integer (Bits (V) xor Flag));

   function Payload (V : Row) return Position
   is (Integer (Bits (V) and (Flag - 1)));
end BWT_Induced.Suffixes.Fast.Tags;
