pragma SPARK_Mode (On);

with Line_Distances;
with Line_Subsequences;
with Sequence_Diffs.Distances.Shortest_Scripts;

package Line_Shortest_Scripts is new
  Line_Distances.Shortest_Scripts (Line_Subsequences);
