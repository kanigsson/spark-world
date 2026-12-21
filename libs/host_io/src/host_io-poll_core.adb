package body Host_IO.Poll_Core
  with SPARK_Mode
is
   procedure Raw_Poll
     (FDs, Writes    : Numbers;
      Count, Timeout : Integer;
      Active         : out Numbers;
      Error          : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_poll",
     Always_Terminates => False,
     Global            => (In_Out => Byte_IO.Streams),
     Pre               =>
       Count in 1 .. 64
       and then Count = FDs'Length
       and then Count = Writes'Length
       and then Count = Active'Length
       and then Timeout >= 0;
   procedure Poll
     (FDs, Writes : Numbers;
      Timeout     : Natural;
      Triggered   : out Numbers;
      Result      : out Status)
   is
      Error : Integer;
   begin
      Raw_Poll (FDs, Writes, FDs'Length, Timeout, Triggered, Error);
      if Error /= 0 then
         Triggered := [others => 0];
         Result := (if Error = 4 then Interrupted else IO_Error);
      else
         Result :=
           (if (for some X of Triggered => X /= 0) then Ok else Timed_Out);
      end if;
   end Poll;
end Host_IO.Poll_Core;
