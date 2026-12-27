package Merge_Analysis is
   type Selection is (Report, Clean_1, Clean_2, Conflict);
   type Output is (Merged, Left_Patch, Right_Patch);

   procedure Analyze
     (Base, Left, Right : String;
      Select_Path       : Selection;
      Show              : Output;
      Limit             : Positive);
end Merge_Analysis;
