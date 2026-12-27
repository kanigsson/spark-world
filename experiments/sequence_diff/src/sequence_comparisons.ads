with Sequence_Diffs;
with Sequence_Diffs.Alignments;
with Sequence_Diffs.Anchors;
with Sequence_Diffs.Classes;
with Sequence_Diffs.Distances;
with Sequence_Diffs.Distances.Bit_Vectors;
with Sequence_Diffs.Distances.Correspondence;
with Sequence_Diffs.Distances.Correspondence.Bands;
with Sequence_Diffs.Distances.Correspondence.History;
with Sequence_Diffs.Distances.Readable;
with Sequence_Diffs.Distances.Shortest_Scripts;
with Sequence_Diffs.Distances.Subsequences;

--  A single instantiation for clients using several comparison methods.
--  Hash is an accelerator for Patience and Histogram. Collisions are valid.

generic
   type Element is private;
   Default_Element : Element;
   with function Hash (Value : Element) return Natural;
package Sequence_Comparisons with SPARK_Mode, Pure is
   package Edits is new Sequence_Diffs (Element, Default_Element);
   package Distances is new Edits.Distances;
   package Correspondence is new Distances.Correspondence;
   package Bands is new Correspondence.Bands;
   package History is new Correspondence.History (Bands);
   package Dense_History is new
     History.Steps (Correspondence.Table, History.Lookup);
   package Banded_History is new History.Steps (Bands.Band, History.Lookup);
   package LCS is new Distances.Subsequences;
   package Shortest is new Distances.Shortest_Scripts (LCS);
   package Bit_Vectors is new Distances.Bit_Vectors;
   package Alignments is new Edits.Alignments;
   package Classes is new Edits.Classes (Hash);
   package Anchors is new Edits.Anchors (Classes);
   package Readable is new Distances.Readable (Anchors, Shortest);
end Sequence_Comparisons;
