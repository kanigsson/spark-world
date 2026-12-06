with Repo_Text; use Repo_Text;
with Unified_Diff_Output;
with Unified_Rows;
with Unified_Syntax;

package Repo_Edits
  with SPARK_Mode, Pure, Always_Terminates
is
   function Editable
     (Old : String; First, Stop : Offset; Bytes : String) return Boolean
   is (Unified_Rows.File_OK (Old)
       and then Unified_Rows.File_OK (Bytes)
       and then First <= Stop
       and then Stop <= Old'Length
       and then Bytes'Length
                <= Unified_Rows.Max_File - (Old'Length - (Stop - First)));

   --  Applying the returned unified patch to Old reconstructs the same
   --  byte splice the publisher installs, even for a bad layout proposal.
   function Preview
     (Old : String; First, Stop : Offset; Bytes, Proposal : String)
      return String
   with
     Pre  =>
       Editable (Old, First, Stop, Bytes)
       and then Proposal'First = 1
       and then Proposal'Length <= Unified_Syntax.Max_Input,
     Post =>
       Unified_Diff_Output.Reconstructs
         (Old, Replace (Old, First, Stop, Bytes), Preview'Result);
end Repo_Edits;
