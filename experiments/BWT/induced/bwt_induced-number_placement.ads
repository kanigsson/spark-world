pragma SPARK_Mode (On);
with BWT_Induced.Placement;
with BWT_Induced.Number_Cycles;

private package BWT_Induced.Number_Placement is new
  BWT_Induced.Placement (Natural, Numbers, Number_Cycles);
