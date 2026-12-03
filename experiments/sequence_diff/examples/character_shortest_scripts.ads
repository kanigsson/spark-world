pragma SPARK_Mode (On);

with Character_Distances;
with Character_Subsequences;
with Sequence_Diffs.Distances.Shortest_Scripts;

package Character_Shortest_Scripts is new
  Character_Distances.Shortest_Scripts (Character_Subsequences);
