with Ada.Strings.Unbounded;

package Merge_Analysis is
   type Operation is (Ordinary, Classify, Explain, Regions);
   type Selection is (Report, Clean_1, Clean_2, Conflict);
   type Output is (Merged, Left_Patch, Right_Patch);

   Default_Limit : constant := 1_000_000;
   type Verdict is (Inevitable, Mixed, Conditional, Ambiguous, Unique);
   type Agreement is
     (First_Example,
      Second_Example,
      Another_Clean,
      Markers,
      Impossible,
      Unknown);
   type Review_Result is record
      Kind          : Verdict := Unique;
      Ambiguities   : Natural := 0;
      First, Second : Ada.Strings.Unbounded.Unbounded_String;
      Recorded      : Agreement := Unknown;
   end record;

   --  Construct two whole-file examples differing at every ambiguous
   --  region. A single clean output occupies First only. For an inevitable
   --  conflict neither is set. Diff_Text.Limit_Error means no verdict.
   --  Recorded = Unknown if only the extra membership search hit its limit.
   procedure Inspect
     (Base, Left, Right, Recorded : String;
      Result                      : out Review_Result;
      Limit                       : Positive := Default_Limit);

   procedure Analyze
     (Base, Left, Right : String;
      Select_Path       : Selection;
      Show              : Output;
      Limit             : Positive;
      Mode              : Operation;
      Candidate         : String;
      Region            : Natural);
end Merge_Analysis;
