package body Civil_Time.Dates
  with SPARK_Mode
is
   --  Adjacent boundaries agree with the calendar rules, including
   --  centuries, February and the last day of the supported range.
   procedure Check_Year (Y : Year_Number)
   with
     Ghost => Static,
     Post  => Year_Start (Y + 1) = Year_Start (Y) + Month_Start (Y, 13)
   is
   begin
      null;
   end Check_Year;

   procedure Check_Month (Y : Year_Number; M : Month_Number)
   with
     Ghost => Static,
     Post  =>
       Month_Start (Y, M + 1) = Month_Start (Y, M) + Days_In_Month (Y, M)
   is
   begin
      null;
   end Check_Month;

   function From_Index (Index : Day_Index) return Date is
      Low    : Year_Number := 1;
      High   : Year_Bound := Year_Bound'Last;
      M      : Month_Number := 1;
      Offset : Natural;
   begin
      while High - Low > 1 loop
         pragma Loop_Variant (Decreases => High - Low);
         pragma Loop_Invariant (Low < High);
         pragma
           Loop_Invariant
             (Year_Start (Low) <= Index and Index < Year_Start (High));
         declare
            Mid : constant Year_Number := Low + (High - Low) / 2;
         begin
            if Year_Start (Mid) <= Index then
               Low := Mid;
            else
               High := Mid;
            end if;
         end;
      end loop;
      Check_Year (Low);
      Offset := Index - Year_Start (Low);
      while Offset >= Month_Start (Low, M + 1) loop
         pragma Loop_Variant (Increases => M);
         pragma Loop_Invariant (Month_Start (Low, M) <= Offset);
         M := M + 1;
      end loop;
      Check_Month (Low, M);
      return (Low, M, Offset - Month_Start (Low, M) + 1);
   end From_Index;

   procedure Round_Trip (D : Date) is
      R : constant Date := From_Index (To_Index (D));
   begin
      pragma Assert (R.Year = D.Year);
      pragma Assert (R.Month = D.Month);
   end Round_Trip;

   function Add_Days (D : Date; Days : Integer) return Date_Result is
      N : constant Day_Index := To_Index (D);
   begin
      if Days not in -N .. Day_Index'Last - N then
         return (Valid => False);
      end if;
      return (True, From_Index (N + Days));
   end Add_Days;
end Civil_Time.Dates;
