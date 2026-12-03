pragma SPARK_Mode (On);

with Character_Diffs;
with Character_Classes;
with Sequence_Diffs.Anchors;

package Character_Anchors is new Character_Diffs.Anchors (Character_Classes);
