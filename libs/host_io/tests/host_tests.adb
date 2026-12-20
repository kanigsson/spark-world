with Test_Locks;
with Test_Entropy;
with Test_Changes;
with Test_Directories;
with Test_Metadata;
with Test_Text;
with Test_Files;
with Test_Clocks;
with Host_IO;         use Host_IO;
with Host_IO.Process; use Host_IO.Process;
with Test_Checks;     use Test_Checks;

procedure Host_Tests is
   B : String (19 .. 24) := [others => '#'];
   N : Natural;
   R : Status;
begin
   Start ("Host services");
   Argument_Count (N);
   Check (N = 3);
   Argument (0, B, N, R);
   Check (R = No_Space and then N > B'Length);
   Argument (1, B, N, R);
   Check (R = Ok and then N = 0);
   Argument (2, B, N, R);
   Check (R = No_Space and then N = 7 and then B = "######");
   Argument (3, B, N, R);
   Check (R = Ok and then N = 6 and then B = "abc123");
   Argument (4, B, N, R);
   Check (R = Missing and then B = "abc123");
   Variable ("WORLD_ABSENT", B, N, R);
   Check (R = Missing and then N = 0);
   Variable ("WORLD_EMPTY", B, N, R);
   Check (R = Ok and then N = 0);
   Variable ("WORLD_LONG", B, N, R);
   Check (R = No_Space and then N = 8 and then B = "abc123");
   Variable ("WORLD_RAW", B, N, R);
   Check
     (R = Ok and then N = 2 and then B (19 .. 20) = "x" & Character'Val (255));
   Variable ("", B, N, R);
   Check (R = Invalid_Name);
   Variable ("X=Y", B, N, R);
   Check (R = Invalid_Name);
   Variable ("X" & ASCII.NUL, B, N, R);
   Check (R = Invalid_Name);
   Test_Clocks;
   Test_Files;
   Test_Text;
   Test_Metadata;
   Test_Directories;
   Test_Changes;
   Test_Entropy;
   Test_Locks;
   Report;
   if Failures = 0 then
      Set_Exit_Status (17);
   end if;
end Host_Tests;
