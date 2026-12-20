with Civil_Time.Dates; use Civil_Time.Dates;

--  Civil days have exactly 86,400 seconds. No implicit clock or time zone.

package Civil_Time.Times
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Hour_Number is Natural range 0 .. 23;
   subtype Minute_Number is Natural range 0 .. 59;
   subtype Second_Number is Natural range 0 .. 59;
   subtype Millisecond_Number is Natural range 0 .. 999;

   function Valid_Time
     (Hour, Minute, Second, Millisecond : Integer) return Boolean
   is (Hour in Hour_Number
       and then Minute in Minute_Number
       and then Second in Second_Number
       and then Millisecond in Millisecond_Number);

   type Time_Of_Day is record
      Hour        : Hour_Number;
      Minute      : Minute_Number;
      Second      : Second_Number;
      Millisecond : Millisecond_Number;
   end record;

   Per_Day : constant := 86_400_000;
   subtype Time_Index is Natural range 0 .. Per_Day - 1;

   function Since_Midnight (T : Time_Of_Day) return Time_Index
   is (((T.Hour * 60 + T.Minute) * 60 + T.Second) * 1000 + T.Millisecond);

   function From_Midnight (N : Time_Index) return Time_Of_Day
   is ((N / 3_600_000, N / 60_000 mod 60, N / 1000 mod 60, N mod 1000))
   with Post => Since_Midnight (From_Midnight'Result) = N;

   procedure Round_Trip (T : Time_Of_Day)
   with Ghost => Static, Post => From_Midnight (Since_Midnight (T)) = T;

   type Moment is record
      Day  : Date;
      Time : Time_Of_Day;
   end record;

   subtype Milliseconds is Long_Long_Integer;
   subtype Tick is
     Milliseconds range 0 .. (Milliseconds (Day_Index'Last) + 1) * Per_Day - 1;

   function Ticks (X : Moment) return Tick
   is (Milliseconds (To_Index (X.Day))
       * Per_Day
       + Milliseconds (Since_Midnight (X.Time)));

   function From_Ticks (N : Tick) return Moment
   is ((From_Index (Day_Index (N / Per_Day)),
        From_Midnight (Time_Index (N mod Per_Day))))
   with Post => Ticks (From_Ticks'Result) = N;

   procedure Round_Trip (X : Moment)
   with Ghost => Static, Post => From_Ticks (Ticks (X)) = X;

   function Elapsed (Start, Finish : Moment) return Milliseconds
   is (Ticks (Finish) - Ticks (Start));

   type Moment_Result (Valid : Boolean := False) is record
      case Valid is
         when True =>
            Value : Moment;

         when False =>
            null;
      end case;
   end record;

   function Add (X : Moment; Span : Milliseconds) return Moment_Result
   with
     Post =>
       Add'Result.Valid = (Span in -Ticks (X) .. Tick'Last - Ticks (X))
       and then (if Add'Result.Valid
                 then Elapsed (X, Add'Result.Value) = Span);
end Civil_Time.Times;
