pragma SPARK_Mode (On);
with BWT_Induced.Sorted_Seeding;
with BWT_Induced.number_Cycles;
with BWT_Induced.number_Placement;

private package BWT_Induced.number_Seeding is new
  BWT_Induced.Sorted_Seeding
    (Natural,
     Numbers,
     number_Cycles,
     number_Placement);
