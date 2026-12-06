with Spark_Diffs;
with Line_Distances;
with Line_Shortest_Scripts;
with Sequence_Diffs.Classes;
with Sequence_Diffs.Anchors;
with Sequence_Diffs.Distances.Readable;

package Line_Readable_Diffs
  with SPARK_Mode
is
   function Hash (Value : Natural) return Natural
   is (Value);
   package Classes is new Spark_Diffs.Classes (Hash);
   package Anchors is new Spark_Diffs.Anchors (Classes);
   package Readable is new
     Line_Distances.Readable (Anchors, Line_Shortest_Scripts);
end Line_Readable_Diffs;
