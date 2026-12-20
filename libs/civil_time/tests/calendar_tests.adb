with Civil_Time.Dates; use Civil_Time.Dates;
with Civil_Time;       use Civil_Time;
with Test_Checks;      use Test_Checks;

procedure Calendar_Tests is
   First : constant Date := (1, 1, 1);
   Last  : constant Date := (9999, 12, 31);
   N     : Natural := 0;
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
   Report;
end Calendar_Tests;
