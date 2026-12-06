package body Repo_Edits
  with SPARK_Mode
is
   function Preview
     (Old : String; First, Stop : Offset; Bytes, Proposal : String)
      return String
   is
      Candidate : constant String := Replace (Old, First, Stop, Bytes);
   begin
      return Unified_Diff_Output.Render (Old, Candidate, Proposal);
   end Preview;
end Repo_Edits;
