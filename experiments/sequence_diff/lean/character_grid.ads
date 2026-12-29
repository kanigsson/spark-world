pragma SPARK_Mode (On);
with Character_Diffs;
with Character_Distances;
with Character_Correspondence;
with Grid_Bridge;

package Character_Grid is new
  Grid_Bridge (Character_Diffs, Character_Distances, Character_Correspondence);
