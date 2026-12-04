pragma SPARK_Mode (On);
with BWT_Induced.Restoration;
with BWT_Induced.Byte_Cycles;

private package BWT_Induced.Byte_Restoration is new
  BWT_Induced.Restoration (Character, String, Byte_Cycles);
