with Host_IO;     use Host_IO;
with Host_IO.Entropy;
with Test_Checks; use Test_Checks;

procedure Test_Entropy is
   B : String (Integer'Last - 8192 .. Integer'Last);
   N : Natural;
   R : Status;
begin
   Entropy.Fill (B (B'First .. B'First - 1), N, R);
   Check (R = Ok and then N = 0);
   Entropy.Fill (B, N, R);
   Check (R = Ok and then N = B'Length);
end Test_Entropy;
