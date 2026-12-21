with Host_IO.Polling;
with Host_IO.Sockets.Streams;   use Host_IO.Sockets.Streams;
with Host_IO.Sockets;           use Host_IO.Sockets;
with Host_IO;                   use Host_IO;
with Host_IO.Processes;         use Host_IO.Processes;
with Host_IO.Processes.Capture; use Host_IO.Processes.Capture;
with Host_IO.Pipes;

procedure Exhaustion is
   Args           : Vector (1);
   A, B, C, D     : Pipe_End;
   R              : Status;
   Output, Errors : String (1 .. 0);
   S              : Report;
   L, Duplicate   : Listener;
   Client         : Stream;
   Target         : constant Endpoint := Local ("low-limit.sock");
begin
   --  Only five spare descriptors. The third pipe cannot be created.
   for Trial in 1 .. 3 loop
      Run ("/bin/true", Args, "", Output, Errors, 1000, S);
      pragma Assert (S.Result = Limit_Exceeded and then S.Finish.State = Lost);
   end loop;
   --  Repeated failures after socket creation must leave all five
   --  descriptors available for a listener and two pipe pairs.
   for Trial in 1 .. 10 loop
      Connect (Client, Local ("absent.sock"), Polling.Instant'Last, R);
      pragma Assert (R = Missing and then Reclaimed (Client));
   end loop;
   Listen (L, Target, R);
   pragma Assert (R = Ok);
   for Trial in 1 .. 10 loop
      Listen (Duplicate, Target, R);
      pragma Assert (R = Address_In_Use and then Reclaimed (Duplicate));
   end loop;
   Pipes.Open (A, B, R);
   pragma Assert (R = Ok);
   Pipes.Open (C, D, R);
   pragma Assert (R = Ok);
   Connect (Client, Target, Polling.Instant'Last, R);
   pragma Assert (R = Limit_Exceeded and then Reclaimed (Client));
   Close (L, R);
   Pipes.Close (A, R);
   Pipes.Close (B, R);
   Pipes.Close (C, R);
   Pipes.Close (D, R);
end Exhaustion;
