with Test_Timestamps;
with Civil_Time.Times; use Civil_Time.Times;
with Civil_Time.Dates; use Civil_Time.Dates;
with Civil_Time;       use Civil_Time;
with Test_Checks;      use Test_Checks;

procedure Calendar_Tests is
   First    : constant Date := (1, 1, 1);
   Last     : constant Date := (9999, 12, 31);
   N        : Natural := 0;
   Midnight : constant Time_Of_Day := (0, 0, 0, 0);
   Final    : constant Time_Of_Day := (23, 59, 59, 999);
   Origin   : constant Moment := (First, Midnight);
   Limit    : constant Moment := (Last, Final);
   Before   : constant Moment := ((2000, 2, 28), Final);
   After    : constant Moment := ((2000, 2, 29), Midnight);
begin
   Start ("Civil time");
   Check (Valid_Date (2000, 2, 29));
   Check (not Valid_Date (1900, 2, 29));
   Check (not Valid_Date (2100, 2, 29));
   Check (Valid_Date (2024, 2, 29));
   Check (not Valid_Date (0, 1, 1));
   Check (not Valid_Date (10000, 1, 1));
   Check (not Valid_Date (2000, 0, 1));
   Check (not Valid_Date (2000, 13, 1));
   Check (not Valid_Date (2000, 1, 0));
   Check (not Valid_Date (2000, 4, 31));
   Check (Valid_Date (1, 1, 1) and Valid_Date (9999, 12, 31));
   Check (Day_Of_Week (First) = Monday);
   Check (Day_Of_Week ((1970, 1, 1)) = Thursday);
   Check (Day_Of_Week ((2000, 1, 1)) = Saturday);
   Check (Day_Of_Week (Last) = Friday);
   Check (Days_Between (Last, First) = -3_652_058);
   Check (Add_Days (First, Day_Index'Last) = (True, Last));
   Check (Add_Days ((2000, 3, 1), -1) = (True, (2000, 2, 29)));
   Check (Add_Days ((1900, 2, 28), 1) = (True, (1900, 3, 1)));
   Check (not Add_Days (First, -1).Valid);
   Check (not Add_Days (Last, 1).Valid);
   Check (not Add_Days (Last, Integer'First).Valid);
   Check (not Add_Days (Last, Integer'Last).Valid);
   for Y in Year_Number loop
      for M in Month_Number loop
         for D in 1 .. Days_In_Month (Y, M) loop
            Check (To_Index ((Y, M, D)) = N);
            Check (From_Index (N) = (Y, M, D));
            N := N + 1;
         end loop;
      end loop;
   end loop;
   Check (N = 3_652_059);
   Check (not Valid_Time (24, 0, 0, 0));
   Check (not Valid_Time (0, 60, 0, 0));
   Check (not Valid_Time (0, 0, 60, 0));
   Check (not Valid_Time (0, 0, 0, 1000));
   Check (not Valid_Time (0, 0, 0, -1));
   Check (Since_Midnight (Final) = 86_399_999);
   Check (From_Midnight (0) = Midnight);
   for S in 0 .. 86_399 loop
      declare
         T : constant Time_Of_Day :=
           (S / 3600, S / 60 mod 60, S mod 60, S mod 1000);
      begin
         Check (Since_Midnight (T) = S * 1000 + S mod 1000);
         Check (From_Midnight (Since_Midnight (T)) = T);
      end;
   end loop;
   Check (Ticks (Origin) = 0 and Ticks (Limit) = 315_537_897_599_999);
   Check (Elapsed (Limit, Origin) = -Tick'Last);
   Check (Add (Origin, Tick'Last) = (True, Limit));
   Check (Add (Limit, -Tick'Last) = (True, Origin));
   Check (Add (Before, 1) = (True, After));
   Check (Add (After, -1) = (True, Before));
   Check (Add (After, Per_Day) = (True, ((2000, 3, 1), Midnight)));
   Check (Add (After, 0) = (True, After));
   Check (not Add (Limit, 1).Valid);
   Check (not Add (Origin, -1).Valid);
   Check (not Add (Limit, Milliseconds'Last).Valid);
   Check (not Add (After, Milliseconds'First).Valid);
   Test_Timestamps;
   Report;
end Calendar_Tests;
