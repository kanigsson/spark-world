with Civil_Time.Times; use Civil_Time.Times;

package Host_IO.Clocks
  with
    SPARK_Mode,
    Abstract_State => (Sources with External => Async_Writers),
    Initializes    => null
is
   Epoch : constant Moment := ((1970, 1, 1), (0, 0, 0, 0));
   function To_Unix (UTC : Moment) return Milliseconds
   is (Elapsed (Epoch, UTC));

   function From_Unix (Stamp : Milliseconds) return Moment_Result
   is (Add (Epoch, Stamp))
   with
     Post =>
       From_Unix'Result.Valid
       = (Stamp in -Ticks (Epoch) .. Tick'Last - Ticks (Epoch))
       and then (if From_Unix'Result.Valid
                 then To_Unix (From_Unix'Result.Value) = Stamp);

   --  A timespec uses floor seconds and a nonnegative fractional part.
   subtype Nanoseconds is Natural range 0 .. 999_999_999;
   subtype Safe_Seconds is
     Milliseconds
       range Milliseconds'First / 1000 .. (Milliseconds'Last - 999) / 1000;
   function Combine
     (Seconds : Safe_Seconds; Nanos : Nanoseconds) return Milliseconds
   is (Seconds * 1000 + Milliseconds (Nanos / 1_000_000))
   with Post => Combine'Result - Seconds * 1000 in 0 .. 999;

   procedure Wall_Time (UTC : out Moment; Result : out Status)
   with
     Global => (Input => Sources),
     Post   =>
       Result in Ok | IO_Error | Limit_Exceeded
       and then (if Result /= Ok then UTC = Epoch);

   --  Only differences between successful samples are meaningful.
   subtype Counter is Milliseconds range 0 .. Milliseconds'Last;
   procedure Monotonic (Reading : out Counter; Result : out Status)
   with
     Global => (Input => Sources),
     Post   =>
       Result in Ok | IO_Error | Limit_Exceeded
       and then (if Result /= Ok then Reading = 0);
end Host_IO.Clocks;
