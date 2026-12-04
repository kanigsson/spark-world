pragma SPARK_Mode (On);
with BWT_Induced.Sorted_Seeding;
with BWT_Induced.byte_Cycles;
with BWT_Induced.byte_Placement;

private package BWT_Induced.byte_Seeding is new
  BWT_Induced.Sorted_Seeding (Character, String, byte_Cycles, byte_Placement);
