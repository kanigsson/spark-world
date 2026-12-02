pragma SPARK_Mode (On);
with BWT_Induced.Expansion;
with BWT_Induced.Number_Cycles;

private package BWT_Induced.Number_Expansion is new
  BWT_Induced.Expansion (Natural, Numbers, Number_Cycles);
