package Merge_Analysis is
   type Operation is (Ordinary, Classify, Explain, Regions);
   type Selection is (Report, Clean_1, Clean_2, Conflict);
   type Output is (Merged, Left_Patch, Right_Patch);

   procedure Analyze
     (Base, Left, Right : String;
      Select_Path       : Selection;
      Show              : Output;
      Limit             : Positive;
      Mode              : Operation;
      Candidate         : String;
      Region            : Natural);
end Merge_Analysis;
