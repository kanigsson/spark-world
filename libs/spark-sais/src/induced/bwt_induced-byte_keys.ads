pragma SPARK_Mode (On);
with BWT_Induced.Keys;
with BWT_Induced.Byte_Cycles;
with BWT_Induced.Byte_Naming;

private package BWT_Induced.Byte_Keys is new
  BWT_Induced.Keys (Character, String, Byte_Cycles, Byte_Naming);
