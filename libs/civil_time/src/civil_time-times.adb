package body Civil_Time.Times
  with SPARK_Mode
is
   procedure Round_Trip (T : Time_Of_Day) is
   begin
      null;
   end Round_Trip;

   procedure Round_Trip (X : Moment) is
   begin
      Dates.Round_Trip (X.Day);
      Round_Trip (X.Time);
   end Round_Trip;

   function Add (X : Moment; Span : Milliseconds) return Moment_Result is
      N : constant Tick := Ticks (X);
   begin
      if Span not in -N .. Tick'Last - N then
         return (Valid => False);
      end if;
      return (True, From_Ticks (N + Span));
   end Add;
end Civil_Time.Times;
