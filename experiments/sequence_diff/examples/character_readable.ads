pragma SPARK_Mode (On);

with Character_Distances;
with Character_Anchors;
with Character_Shortest_Scripts;
with Sequence_Diffs.Distances.Readable;

package Character_Readable is new
  Character_Distances.Readable (Character_Anchors, Character_Shortest_Scripts);
