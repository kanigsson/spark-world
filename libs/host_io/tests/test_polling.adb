with Host_IO;         use Host_IO;
with Host_IO.Pipes;
with Host_IO.Polling; use Host_IO.Polling;
with Test_Checks;     use Test_Checks;

procedure Test_Polling is
   A, B, Empty : Pipe_End;
   R           : Status;
   E           : Ready;
   N           : Natural;
begin
   Check (Deadline (Instant'Last - 2, 3) = Instant'Last);
   Check (Remaining (42, Deadline (42, 350)) = 350);
   Check (Remaining (43, 42) = 0 and then Remaining (42, 42) = 0);
   Check (Remaining (0, Instant'Last) = Natural'Last);
   Pipes.Open (A, B, R);
   Wait (Empty, A, Empty, 1, E, R);
   Check (R = Timed_Out and then E = None);
   Wait (B, A, Empty, 0, E, R);
   Check (R = Ok and then E = (True, False, False));
   Pipes.Write (B, "x", N, R);
   Wait (B, A, Empty, 0, E, R);
   Check (R = Ok and then E = (True, True, False));
   Pipes.Close (B, R);
   Wait (B, Empty, A, 0, E, R);
   Check (R = Ok and then E = (False, False, True));
   Pipes.Close (A, R);
end Test_Polling;
