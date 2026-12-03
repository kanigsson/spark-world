pragma SPARK_Mode (On);

with Character_Diffs;
with Character_Hashes;
with Sequence_Diffs.Classes;

package Character_Classes is new
  Character_Diffs.Classes (Character_Hashes.Hash);
