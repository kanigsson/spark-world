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
begin
   --  Only five spare descriptors. The third pipe cannot be created.
   for Trial in 1 .. 3 loop
      Run ("/bin/true", Args, "", Output, Errors, 1000, S);
      pragma Assert (S.Result = Limit_Exceeded and then S.Finish.State = Lost);
   end loop;
   Pipes.Open (A, B, R);
   pragma Assert (R = Ok);
   Pipes.Open (C, D, R);
   pragma Assert (R = Ok);
   Pipes.Close (A, R);
   Pipes.Close (B, R);
   Pipes.Close (C, R);
   Pipes.Close (D, R);
end Exhaustion;
