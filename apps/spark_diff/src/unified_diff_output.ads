with Unified_Patches; use Unified_Patches;
with Unified_Rows;    use Unified_Rows;
with Unified_Rules;   use Unified_Rules;
with Unified_Syntax;  use Unified_Syntax;

package Unified_Diff_Output
  with SPARK_Mode, Pure, Always_Terminates
is
   function Reconstructs (Old, Target, Patch : String) return Boolean
   is (Supported (Old, Patch)
       and then Meaning (Old, Patch) = (True, Target'Length)
       and then Describes (Old, Patch, Target, Start, 0))
   with Ghost, Pre => File_OK (Old) and then File_OK (Target);

   --  A proposed compact or minimal layout can come from any diff engine.
   --  The output theorem is unconditional on its edits, line IDs and bytes.
   function Render (Old, Target, Proposal : String) return String
   with
     Pre  =>
       File_OK (Old)
       and then File_OK (Target)
       and then Proposal'First = 1
       and then Proposal'Length <= Max_Input,
     Post => Reconstructs (Old, Target, Render'Result);
   procedure Lemma_Roundtrip (Old, Target, Proposal : String)
   with
     Ghost,
     Pre =>
       File_OK (Old)
       and then File_OK (Target)
       and then Proposal'First = 1
       and then Proposal'Length <= Max_Input;
end Unified_Diff_Output;
