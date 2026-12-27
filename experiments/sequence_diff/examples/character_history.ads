pragma SPARK_Mode (On);

with Character_Correspondence;
with Character_Bands;
with Sequence_Diffs.Distances.Correspondence.History;

package Character_History is
   package History is new Character_Correspondence.History (Character_Bands);
   package Dense is new
     History.Steps (Character_Correspondence.Table, History.Lookup);
   package Banded is new History.Steps (Character_Bands.Band, History.Lookup);
end Character_History;
