with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Spark_Diffs;

--  Ordinary Ada adapter: line interning and layout proposals for the checked renderer.

package Diff_Text is
   --  A configured search or table bound was reached.
   Limit_Error : exception;

   package Lines is new
     Ada.Containers.Vectors
       (Positive,
        Ada.Strings.Unbounded.Unbounded_String,
        Ada.Strings.Unbounded."=");
   type Dictionary is record
      Values : Lines.Vector;
   end record;
   type Sequence_Access is access Spark_Diffs.Sequence;
   procedure Intern_Pair
     (Old, New_Text : String;
      Symbols       : out Dictionary;
      A, B          : out Sequence_Access);
   function Proposal
     (S                    : Spark_Diffs.Script;
      Symbols              : Dictionary;
      Old_Label, New_Label : String;
      Context              : Natural) return String;
end Diff_Text;
