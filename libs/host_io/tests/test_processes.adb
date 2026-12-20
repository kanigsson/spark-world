with Host_IO;           use Host_IO;
with Host_IO.Processes; use Host_IO.Processes;
with Test_Checks;       use Test_Checks;

procedure Test_Processes is
   V   : Vector (5);
   Top : constant String (Integer'Last - 2 .. Integer'Last) := "a b";
   R   : Status;
begin
   Append (V, "", R);
   Check (R = Ok and then Used (V) = 1);
   Append (V, "a" & ASCII.NUL, R);
   Check (R = Invalid_Name and then Used (V) = 1);
   Append (V, Top, R);
   Check (R = Ok and then Used (V) = 5);
   Append (V, "", R);
   Check (R = No_Space and then Used (V) = 5);
end Test_Processes;
