pragma SPARK_Mode (On);
with BWT_Induced.Keys;
with BWT_Induced.Number_Cycles;
with BWT_Induced.Number_Naming;

private package BWT_Induced.Number_Keys is new
  BWT_Induced.Keys (Natural, Numbers, Number_Cycles, Number_Naming);
