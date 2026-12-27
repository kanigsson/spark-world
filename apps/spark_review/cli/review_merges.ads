with Ada.Containers.Indefinite_Ordered_Maps;
with Ada.Strings.Unbounded;
with Git_Changes;
with Merge_Analysis;

--  Git object selection for a two-parent review. All paths are literal
--  names from captures with the caller's original filters.

package Review_Merges
  with SPARK_Mode => Off
is
   type Inputs is limited private;

   procedure Prepare
     (Data    : out Inputs;
      Repo    : Git_Changes.Repository;
      Changes : Git_Changes.Change_Set;
      Paths   : Git_Changes.Pathspec_Array;
      Options : Git_Changes.Capture_Options);

   function Count (Data : Inputs) return Natural;
   function Next_Path (Data : Inputs) return String;

   --  Consume a candidate when its ordinary diff is visited. Remaining
   --  candidates have the same recorded bytes as the first parent.
   type File_State is (Changed, Excluded, Unchanged);
   procedure Take
     (Data     : in out Inputs;
      Name     : String;
      Limit    : Positive;
      State    : File_State;
      Parent   : Ada.Strings.Unbounded.Unbounded_String;
      Recorded : Ada.Strings.Unbounded.Unbounded_String;
      Note     : out Ada.Strings.Unbounded.Unbounded_String;
      Examples : out Merge_Analysis.Review_Result);
private
   type Pair is record
      L, R : Positive;
   end record;
   package Pairs is new Ada.Containers.Indefinite_Ordered_Maps (String, Pair);
   type Inputs is limited record
      Left, Right : Git_Changes.Change_Set;
      Pending     : Pairs.Map;
   end record;
end Review_Merges;
