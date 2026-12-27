with Git_Changes;
with Review_Documents;
with Text_Diffs;

package Review_Repository
  with SPARK_Mode => Off
is
   function Commit_Change
     (Repo : Git_Changes.Repository; Revision : String)
      return Git_Changes.Comparison;

   procedure Load
     (Repo         : Git_Changes.Repository;
      Comparison   : Git_Changes.Comparison;
      Paths        : Git_Changes.Pathspec_Array;
      Context      : Natural;
      Method       : Text_Diffs.Algorithm;
      D            : in out Review_Documents.Document;
      Show_Message : Boolean;
      Merge_Limit  : Natural);
end Review_Repository;
