pragma SPARK_Mode (On);
with BWT_Induced.Restoration;
with BWT_Induced.Number_Cycles;

private package BWT_Induced.Number_Restoration is new
  BWT_Induced.Restoration (Natural, Numbers, Number_Cycles);
