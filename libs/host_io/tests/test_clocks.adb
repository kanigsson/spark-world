with Host_IO;          use Host_IO;
with Host_IO.Clocks;   use Host_IO.Clocks;
with Civil_Time.Times; use Civil_Time.Times;
with Test_Checks;      use Test_Checks;

procedure Test_Clocks is
   R             : Status;
   Now           : Moment;
   Before, After : Counter;
begin
   Check (From_Unix (0) = (True, Epoch));
   Check (From_Unix (-1) = (True, ((1969, 12, 31), (23, 59, 59, 999))));
   Check (From_Unix (951_782_400_000) = (True, ((2000, 2, 29), (0, 0, 0, 0))));
   Check (From_Unix (-62_135_596_800_000).Valid);
   Check (not From_Unix (-62_135_596_800_001).Valid);
   Check (From_Unix (253_402_300_799_999).Valid);
   Check (not From_Unix (253_402_300_800_000).Valid);
   Check (not From_Unix (Milliseconds'First).Valid);
   Check (not From_Unix (Milliseconds'Last).Valid);
   Check (Combine (-1, 999_999_999) = -1);
   Check (Combine (1, 1_999_999) = 1001);
   Monotonic (Before, R);
   Check (R = Ok);
   Wall_Time (Now, R);
   Check (R = Ok and then To_Unix (Now) > 0);
   Monotonic (After, R);
   Check (R = Ok and then After >= Before);
end Test_Clocks;
