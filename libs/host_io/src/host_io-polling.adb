package body Host_IO.Polling
  with SPARK_Mode
is
   procedure Raw_Poll
     (A, B, C, Timeout : Integer; X, Y, Z, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_poll",
     Always_Terminates => False,
     Global            => (In_Out => Byte_IO.Streams),
     Pre               => Timeout >= 0;
   procedure Wait
     (Send, Receive, Errors : Pipe_End;
      Timeout_MS            : Natural;
      Events                : out Ready;
      Result                : out Status)
   is
      X, Y, Z, Error : Integer;
   begin
      Raw_Poll
        (Number (Send),
         Number (Receive),
         Number (Errors),
         Timeout_MS,
         X,
         Y,
         Z,
         Error);
      Events := None;
      if Error /= 0 then
         Result := (if Error = 4 then Would_Block else IO_Error);
      else
         Events :=
           (X /= 0 and then not Reclaimed (Send),
            Y /= 0 and then not Reclaimed (Receive),
            Z /= 0 and then not Reclaimed (Errors));
         Result := (if Events = None then Timed_Out else Ok);
      end if;
   end Wait;
end Host_IO.Polling;
