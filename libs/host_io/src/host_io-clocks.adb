package body Host_IO.Clocks
  with SPARK_Mode, Refined_State => (Sources => OS.Source)
is
   package OS
     with
       Abstract_State => (Source with External => Async_Writers),
       Initializes    => null
   is
      procedure Sample
        (Steady       : Integer;
         Seconds      : out Long_Long_Integer;
         Nanos, Error : out Integer)
      with Always_Terminates, Global => (Input => Source);
   end OS;
   package body OS
     with SPARK_Mode => Off
   is
      procedure Sample
        (Steady       : Integer;
         Seconds      : out Long_Long_Integer;
         Nanos, Error : out Integer)
      is
         procedure Get_Time
           (Kind : Integer; S : out Long_Long_Integer; NS, Code : out Integer)
         with Import, Convention => C, External_Name => "host_clock";
      begin
         Get_Time (Steady, Seconds, Nanos, Error);
      end Sample;
   end OS;

   procedure Read
     (Steady : Boolean; Stamp : out Milliseconds; Result : out Status)
   with
     Global => (Input => OS.Source),
     Post   =>
       Result in Ok | IO_Error | Limit_Exceeded
       and then (if Result /= Ok then Stamp = 0)
       and then (if Steady then Stamp >= 0)
   is
      Seconds      : Milliseconds;
      Nanos, Error : Integer;
   begin
      OS.Sample (Boolean'Pos (Steady), Seconds, Nanos, Error);
      Stamp := 0;
      if Error /= 0
        or else Nanos not in Nanoseconds
        or else (Steady and Seconds < 0)
      then
         Result := IO_Error;
      elsif Seconds not in Safe_Seconds then
         Result := Limit_Exceeded;
      else
         Stamp := Combine (Seconds, Nanos);
         Result := Ok;
      end if;
   end Read;

   procedure Wall_Time (UTC : out Moment; Result : out Status) is
      Stamp : Milliseconds;
   begin
      Read (False, Stamp, Result);
      UTC := Epoch;
      if Result = Ok then
         declare
            R : constant Moment_Result := From_Unix (Stamp);
         begin
            if R.Valid then
               UTC := R.Value;
            else
               Result := Limit_Exceeded;
            end if;
         end;
      end if;
   end Wall_Time;

   procedure Monotonic (Reading : out Counter; Result : out Status) is
      Stamp : Milliseconds;
   begin
      Read (True, Stamp, Result);
      Reading := Stamp;
   end Monotonic;
end Host_IO.Clocks;
