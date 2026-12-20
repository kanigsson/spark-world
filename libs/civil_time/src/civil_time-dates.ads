--  Day zero is Monday, 0001-01-01.

package Civil_Time.Dates
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Day_Index is Natural range 0 .. 3_652_058;

   --  Include the start of year 10000 and the end of December as
   --  exclusive bounds for the inverse conversion.
   subtype Year_Bound is Positive range 1 .. Year_Number'Last + 1;
   subtype Month_Bound is Positive range 1 .. Month_Number'Last + 1;
   function Year_Start (Year : Year_Bound) return Natural
   is (declare
         Y : constant Natural := Year - 1;
       begin
         365 * Y + Y / 4 - Y / 100 + Y / 400);

   function Month_Start
     (Year : Year_Number; Month : Month_Bound) return Natural
   is ((case Month is
          when 1  => 0,
          when 2  => 31,
          when 3  => 59,
          when 4  => 90,
          when 5  => 120,
          when 6  => 151,
          when 7  => 181,
          when 8  => 212,
          when 9  => 243,
          when 10 => 273,
          when 11 => 304,
          when 12 => 334,
          when 13 => 365)
       + Boolean'Pos (Month > 2 and then Leap (Year)));

   function To_Index (D : Date) return Day_Index
   is (Year_Start (D.Year) + Month_Start (D.Year, D.Month) + D.Day - 1)
   with
     Post =>
       To_Index'Result in Year_Start (D.Year) .. Year_Start (D.Year + 1) - 1;

   function From_Index (Index : Day_Index) return Date
   with Post => To_Index (From_Index'Result) = Index;

   procedure Round_Trip (D : Date)
   with Ghost => Static, Post => From_Index (To_Index (D)) = D;

   type Weekday is
     (Monday, Tuesday, Wednesday, Thursday, Friday, Saturday, Sunday);
   function Day_Of_Week (D : Date) return Weekday
   is (Weekday'Val (To_Index (D) mod 7));

   function Days_Between (Start, Finish : Date) return Integer
   is (To_Index (Finish) - To_Index (Start));

   type Date_Result (Valid : Boolean := False) is record
      case Valid is
         when True =>
            Value : Date;

         when False =>
            null;
      end case;
   end record;

   function Add_Days (D : Date; Days : Integer) return Date_Result
   with
     Post =>
       Add_Days'Result.Valid
       = (Days in -To_Index (D) .. Day_Index'Last - To_Index (D))
       and then (if Add_Days'Result.Valid
                 then Days_Between (D, Add_Days'Result.Value) = Days);
end Civil_Time.Dates;
