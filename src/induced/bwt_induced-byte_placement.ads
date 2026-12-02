pragma SPARK_Mode (On);
with BWT_Induced.Placement;
with BWT_Induced.Byte_Cycles;

private package BWT_Induced.Byte_Placement is new
  BWT_Induced.Placement (Character, String, Byte_Cycles);
