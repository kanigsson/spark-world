with Network_Addresses;
with Ore.Decimals;

package body Host_IO.Resolution
  with SPARK_Mode
is
   procedure Raw_Lookup
     (Host, Service                      : String;
      H_Length, S_Length, Mode, Capacity : Integer;
      Matches                            : out Results;
      N, Error                           : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_resolve",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               =>
       H_Length = Host'Length
       and then S_Length = Service'Length
       and then H_Length in 1 .. 1024
       and then S_Length in 1 .. 255
       and then Capacity = Matches'Length
       and then Capacity <= 64,
     Post              =>
       N in 0 .. Capacity
       and then (if Error = 0 then N > 0)
       and then (if Error = 1 then N = Capacity)
       and then (if Error not in 0 | 1 then N = 0)
       and then (for all I in Matches'Range =>
                   (if I - Matches'First < N then Is_Internet (Matches (I))));

   procedure Lookup
     (Host, Service : String;
      Protocol      : Transport;
      Matches       : out Results;
      Count         : out Natural;
      Result        : out Status)
   is
      use type Ore.Decimals.Read_Status;
      N, Error : Integer;
   begin
      if Host'Length > 1024 or else Service'Length > 255 then
         Result := Limit_Exceeded;
      elsif not Valid_Name (Host)
        or else not Valid_Name (Service)
        or else (for some C of Service =>
                   C not in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '_')
        or else (Service (Service'First) in '-' | '_')
        or else ((for all C of Service => C in '0' .. '9')
                 and then Network_Addresses.Parse_Port (Service).Status
                          /= Ore.Decimals.Ok)
      then
         Result := Invalid_Name;
      else
         Raw_Lookup
           (Host,
            Service,
            Host'Length,
            Service'Length,
            Transport'Pos (Protocol),
            Matches'Length,
            Matches,
            N,
            Error);
         Count := N;
         Result :=
           (case Error is
              when 0      => Ok,
              when 1      => No_Space,
              when 2      => Missing,
              when 3      => Would_Block,
              when others => IO_Error);
         return;
      end if;
      Matches := [others => <>];
      Count := 0;
   end Lookup;
end Host_IO.Resolution;
