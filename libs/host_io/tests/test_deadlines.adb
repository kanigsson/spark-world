with Host_IO;                 use Host_IO;
with Host_IO.Clocks;
with Host_IO.Polling;         use Host_IO.Polling;
with Host_IO.Sockets;         use Host_IO.Sockets;
with Host_IO.Sockets.Streams; use Host_IO.Sockets.Streams;
with Test_Checks;             use Test_Checks;

procedure Test_Deadlines is
   L      : Listener;
   A, B   : Stream;
   Target : constant Endpoint := Local ("deadline.sock");
   Peer   : Endpoint;
   R      : Status;
   N      : Natural;
   Now    : Instant;
   Buffer : String (Positive'Last - 3 .. Positive'Last) := [others => '#'];
   Large  : constant String (1 .. 2**20) := [others => 'z'];
begin
   Listen (L, Target, R);
   Connect (A, Target, 0, R);
   Check (R = Timed_Out and then Reclaimed (A));
   Clocks.Monotonic (Now, R);
   Accept_Until (L, B, Peer, Deadline (Now, 5), R);
   Check (R = Timed_Out and then Reclaimed (B));
   Connect (A, Target, Deadline (Now, 2000), R);
   Accept_Until (L, B, Peer, Deadline (Now, 2000), R);
   Check (R = Ok and then Writable (B));
   Close (L, R);
   Write_All_Until (A, "", 0, N, R);
   Check (R = Ok and then N = 0);
   Read_Exact_Until (B, Buffer (1 .. 0), 0, N, R);
   Check (R = Ok and then N = 0);
   Write_All_Until (A, "xy", Deadline (Now, 2000), N, R);
   Check (R = Ok and then N = 2);
   Clocks.Monotonic (Now, R);
   Read_Exact_Until (B, Buffer, Deadline (Now, 50), N, R);
   Check (R = Timed_Out and then N = 2 and then Buffer = "xy##");
   Write_All_Until (A, "a", Deadline (Now, 2000), N, R);
   Shutdown_Write (A, R);
   Read_Exact_Until (B, Buffer, Deadline (Now, 2000), N, R);
   Check (R = End_Of_Input and then N = 1 and then Buffer = "ay##");
   --  Backpressure while the other side is idle.
   Clocks.Monotonic (Now, R);
   loop
      Write_All_Until (B, Large, Deadline (Now, 100), N, R);
      exit when R /= Ok;
   end loop;
   Check (R = Timed_Out and then N < Large'Length);
   Read_Exact_Until (A, Buffer, Deadline (Now, 2000), N, R);
   Check (R = Ok and then N = 4 and then Buffer = "zzzz");
   Close (A, R);
   Close (B, R);
end Test_Deadlines;
