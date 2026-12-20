with Civil_Time;          use Civil_Time;
with Civil_Time.Times;    use Civil_Time.Times;
with Civil_Time.ISO_8601; use Civil_Time.ISO_8601;
with Test_Checks;         use Test_Checks;

procedure Test_Timestamps is
   Local   : constant Moment := ((2000, 2, 29), (0, 1, 2, 3));
   Prefix  : constant String := "2000-02-29T00:01:02.003";
   Unknown : constant Timestamp := (Local, (Known => False));
   Zero    : constant Timestamp := (Local, (True, 0));
   East    : constant Timestamp := (Local, (True, 345));
   High    : constant String (Positive'Last - 28 .. Positive'Last) :=
     Prefix & "+05:45";
   High_Z  : constant String (Positive'Last - 23 .. Positive'Last) :=
     Prefix & "Z";
   Bad     : String := Prefix & "-01:30";
begin
   Check (Image (Date'(1, 1, 1)) = "0001-01-01");
   Check (Image (Date'(9999, 12, 31)) = "9999-12-31");
   Check (Image (Time_Of_Day'(23, 59, 59, 999)) = "23:59:59.999");
   Check (Image (Zero) = Prefix & "Z");
   Check (Image (Unknown) = Prefix & "-00:00");
   Check (Image (East) = High);
   Check (Parse (High) = (True, East));
   Check (Parse (High_Z) = (True, Zero));
   Check (Parse (Prefix & "+00:00") = (True, Zero));
   Check (Parse (Prefix & "-00:00") = (True, Unknown));
   Check (not To_UTC (Unknown).Valid);
   Check (To_UTC (East) = (True, ((2000, 2, 28), (18, 16, 2, 3))));
   Check
     (To_UTC (Parse ("1999-12-31T23:59:59.999-00:01").Value)
      = (True, ((2000, 1, 1), (0, 0, 59, 999))));
   Check (not To_UTC (Parse ("0001-01-01T00:00:00.000+00:01").Value).Valid);
   Check (not To_UTC (Parse ("9999-12-31T23:59:59.999-00:01").Value).Valid);

   for N in -1439 .. 1439 loop
      declare
         X : constant Timestamp := (Local, (True, N));
      begin
         Check (Parse_Offset (Image (X.Offset)) = (True, X.Offset));
         Check (Parse (Image (X)) = (True, X));
         Check (Elapsed (To_UTC (X).Value, Local) = Milliseconds (N) * 60_000);
      end;
   end loop;

   Check (not Parse_Date ("1900-02-29").Valid);
   Check (not Parse_Date ("0000-01-01").Valid);
   Check (not Parse_Date ("2024-04-31").Valid);
   Check (not Parse_Date ("2024-2-29").Valid);
   Check (not Parse_Time ("00:00:00").Valid);
   Check (not Parse_Time ("24:00:00.000").Valid);
   Check (not Parse_Time ("23:60:00.000").Valid);
   Check (not Parse_Time ("23:59:60.000").Valid);
   Check (not Parse_Time ("12:00:01.0000").Valid);
   Check (not Parse ("").Valid);
   Check (not Parse (Prefix).Valid);
   Check (not Parse (Prefix & "z").Valid);
   Check (not Parse (Prefix & "Z ").Valid);
   Check (not Parse (Prefix & "+24:00").Valid);
   Check (not Parse (Prefix & "-00:60").Valid);
   Check (not Parse (Prefix & "+00:0x").Valid);
   for I in Bad'Range loop
      declare
         Saved : constant Character := Bad (I);
      begin
         Bad (I) := 'x';
         Check (not Parse (Bad).Valid);
         Bad (I) := Saved;
      end;
   end loop;
end Test_Timestamps;
