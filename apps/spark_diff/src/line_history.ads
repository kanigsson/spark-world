pragma SPARK_Mode (On);

with Line_Correspondence;
with Line_Bands;
with Sequence_Diffs.Distances.Correspondence.History;

package Line_History is
   package History is new Line_Correspondence.History (Line_Bands);
   package Dense is new
     History.Steps (Line_Correspondence.Table, History.Lookup);
   package Banded is new History.Steps (Line_Bands.Band, History.Lookup);
end Line_History;
