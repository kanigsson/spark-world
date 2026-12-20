package body Host_IO.Processes
  with SPARK_Mode
is
   procedure Append (V : in out Vector; Value : String; Result : out Status) is
   begin
      if (for some C of Value => C = ASCII.NUL) then
         Result := Invalid_Name;
      elsif Value'Length >= V.Capacity - V.Last then
         Result := No_Space;
      else
         V.Data (V.Last + 1 .. V.Last + Value'Length) := Value;
         V.Last := V.Last + Value'Length + 1;
         V.Data (V.Last) := ASCII.NUL;
         Result := Ok;
      end if;
   end Append;
end Host_IO.Processes;
