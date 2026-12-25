--  Prove the whole public call sequence for arbitrary inputs, without
--  referring to the tree, the NFA, or the private representation.
with Regex;
use type Regex.Compile_Status;

procedure Verify_Client
  (Pattern, Text : String;
   Whole         : Boolean;
   Found         : out Boolean;
   Status        : out Regex.Compile_Status)
with SPARK_Mode, Global => null, Always_Terminates
is
   pragma
     Postcondition
       (Static =>
          (Status = Regex.Success) = Regex.Compilable (Pattern)
          and then (Status = Regex.Pattern_Too_Long)
                   = (Pattern'Length > Regex.Max_Pattern_Length)
          and then (if Regex.Pattern_Valid (Pattern)
                    then Status /= Regex.Syntax_Error)
          and then (if Pattern'Length <= Regex.Max_Pattern_Length
                      and then Regex.Pattern_Valid (Pattern)
                    then
                      (Status = Regex.Node_Limit)
                      = (Regex.Parser_Requirement (Pattern)
                         > Regex.Max_Syntax_Nodes))
          and then (if Status = Regex.Success
                    then Found = Regex.Pattern_Accepts (Pattern, Text, Whole)
                    else not Found));
   Needed : constant Regex.Program_Size := Regex.Capacity_For (Pattern);
   Code   : Regex.Program (Needed.States, Needed.Classes);
begin
   pragma Assert (Static => not Regex.Is_Valid (Code));
   pragma Assert (Static => not Regex.Search (Code, Text));
   Regex.Compile (Pattern, Code, Status);

   --  Without the sizing pass the target has default discriminants.
   --  Prove that Compile preserves them even on a failed compilation.
   declare
      Full        : Regex.Program;
      Full_Status : Regex.Compile_Status;
   begin
      Regex.Compile (Pattern, Full, Full_Status);
      pragma Assert (Static => Full.Capacity = Regex.Program_Capacity'Last);
      pragma Assert (Static => Full.Class_Capacity = Regex.Class_Limit'Last);
      pragma
        Assert
          (Static => (Full_Status = Regex.Success) = (Status = Regex.Success));
   end;

   if Status = Regex.Success then
      declare
         Capacity : constant Natural := Regex.Workspace_Size (Code);
         Work     : Regex.Matcher (Capacity);
      begin
         Regex.Initialize (Work);
         if Whole then
            Regex.Full_Match_With (Code, Text, Work, Found);
         else
            Regex.Search_With (Code, Text, Work, Found);
         end if;
         pragma Assert (Static => Regex.Matcher_Valid (Work));
         Regex.Lemma_Compiled_Match (Code, Pattern, Text, Whole);
      end;
   else
      Found := False;
      pragma Assert (Static => not Regex.Search (Code, Text));
      pragma Assert (Static => not Regex.Full_Match (Code, Text));
      pragma
        Assert
          (Static =>
             (if Status = Regex.State_Limit
              then Needed.States = Regex.Program_Capacity'Last));
   end if;
end Verify_Client;
