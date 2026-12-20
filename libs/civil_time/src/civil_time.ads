package Civil_Time
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Year_Number is Positive range 1 .. 9999;
   subtype Month_Number is Positive range 1 .. 12;
   subtype Day_Number is Positive range 1 .. 31;

   function Leap (Year : Year_Number) return Boolean
   is (Year mod 4 = 0 and then (Year mod 100 /= 0 or else Year mod 400 = 0));

   function Days_In_Month
     (Year : Year_Number; Month : Month_Number) return Day_Number
   is (case Month is
         when 2              => (if Leap (Year) then 29 else 28),
         when 4 | 6 | 9 | 11 => 30,
         when others         => 31)
   with Post => Days_In_Month'Result in 28 .. 31;

   function Valid_Date (Year, Month, Day : Integer) return Boolean
   is (Year in Year_Number
       and then Month in Month_Number
       and then Day in 1 .. Days_In_Month (Year, Month));

   type Date is record
      Year  : Year_Number;
      Month : Month_Number;
      Day   : Day_Number;
   end record
   with Dynamic_Predicate => Date.Day <= Days_In_Month (Date.Year, Date.Month);
end Civil_Time;
