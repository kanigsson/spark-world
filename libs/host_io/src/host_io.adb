package body Host_IO
  with SPARK_Mode
is

   procedure Deliver
     (Value  : String;
      Buffer : in out String;
      Length : out Natural;
      Result : out Status) is
   begin
      Length := Value'Length;
      if Length > Buffer'Length then
         Result := No_Space;
      else
         Fast_Strings.Buffers.Put (Buffer, 0, Value);
         Result := Ok;
      end if;
   end Deliver;
end Host_IO;
