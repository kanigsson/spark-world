pragma SPARK_Mode (On);
with BWT_Induced.Expansion;
with BWT_Induced.Byte_Cycles;

private package BWT_Induced.Byte_Expansion is new
  BWT_Induced.Expansion (Character, String, Byte_Cycles);
