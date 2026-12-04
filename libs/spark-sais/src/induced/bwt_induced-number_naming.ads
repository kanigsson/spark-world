pragma SPARK_Mode (On);
with BWT_Induced.Naming;

private package BWT_Induced.Number_Naming is new
  BWT_Induced.Naming (Natural, Numbers);
