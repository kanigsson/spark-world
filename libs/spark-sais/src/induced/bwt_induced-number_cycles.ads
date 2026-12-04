pragma SPARK_Mode (On);
with BWT_Induced.Cycles;

private package BWT_Induced.Number_Cycles is new
  BWT_Induced.Cycles (Natural, Numbers);
