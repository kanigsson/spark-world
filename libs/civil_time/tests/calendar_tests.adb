with Civil_Time;  use Civil_Time;
with Test_Checks; use Test_Checks;

procedure Calendar_Tests is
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
   Report;
end Calendar_Tests;
