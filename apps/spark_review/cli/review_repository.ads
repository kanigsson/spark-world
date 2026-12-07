with Git_Changes;
with Review_Documents;
with Text_Diffs;

package Review_Repository
  with SPARK_Mode => Off
is
   procedure Load
     (Root       : String;
      Comparison : Git_Changes.Comparison;
      Paths      : Git_Changes.Pathspec_Array;
      Context    : Natural;
      Method     : Text_Diffs.Algorithm;
      D          : in out Review_Documents.Document);
end Review_Repository;
