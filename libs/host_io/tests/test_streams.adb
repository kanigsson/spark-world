with Host_IO;                 use Host_IO;
with Host_IO.Clocks;
with Host_IO.Polling;         use Host_IO.Polling;
with Host_IO.Sockets;         use Host_IO.Sockets;
with Host_IO.Sockets.Streams; use Host_IO.Sockets.Streams;
with Network_Addresses;       use Network_Addresses;
with Test_Checks;             use Test_Checks;

procedure Test_Streams is
   procedure Exchange (Where : Endpoint) is
      L, Other             : Listener;
      A, B                 : Stream;
      Target, Peer, Source : Endpoint;
      R                    : Status;
      Now                  : Instant;
      Buffer               : String (41 .. 44) := [others => '#'];
      N                    : Natural;
      E                    : Flags (7 .. 7);
      procedure Choose (I : Slot; Item : out Poll_Request) is
      begin
         Watch (L, Item);
      end Choose;
      procedure Reading_B (I : Slot; Item : out Poll_Request) is
      begin
         Watch (B, Reading, Item);
      end Reading_B;
   begin
      Listen (L, Where, R, Options => (Reuse_Address => True, others => <>));
      Check (R = Ok and then not Reclaimed (L));
      Local_Address (L, Target, R);
      Check
        (R = Ok
         and then Kind (Target) = Kind (Where)
         and then (if Kind (Where) = Unix_Domain
                   then Target = Where
                   else
                     IP (Target) = IP (Where)
                     and then Port_Number (Target) /= 0));
      Listen (Other, Target, R);
      Check (R = Address_In_Use and then Reclaimed (Other));
      Accept_Connection (L, B, Peer, R);
      Check (R = Would_Block and then Reclaimed (B));
      Clocks.Monotonic (Now, R);
      Connect (A, Target, Deadline (Now, 2000), R);
      Check (R = Ok and then Writable (A));
      Wait (Choose'Access, 1000, E, R);
      Check (R = Ok and then E (7));
      Accept_Connection (L, B, Peer, R);
      Check (R = Ok and then Writable (B));
      Local_Address (A, Source, R);
      Check
        (R = Ok
         and then Peer = Source
         and then Named (Source) = (Kind (Where) /= Unix_Domain));
      Read (B, Buffer, N, R);
      Check (R = Would_Block and then N = 0 and then Buffer = "####");
      Write (A, "a" & ASCII.NUL & "b", N, R);
      Check (R = Ok and then N = 3);
      Shutdown_Write (A, R);
      Check (R = Ok and then not Writable (A));
      Wait (Reading_B'Access, 1000, E, R);
      Check (R = Ok);
      Read (B, Buffer (41 .. 42), N, R);
      Check (R = Ok and then N = 2 and then Buffer = "a" & ASCII.NUL & "##");
      Read (B, Buffer, N, R);
      Check (R = Ok and then N = 1 and then Buffer = "b" & ASCII.NUL & "##");
      Wait (Reading_B'Access, 1000, E, R);
      Read (B, Buffer, N, R);
      Check (R = End_Of_Input and then N = 0);
      Write (B, "x", N, R);
      Check (R = Ok and then N = 1);
      Close (B, R);
      Read_Exact_Until (A, Buffer (41 .. 41), Deadline (Now, 2000), N, R);
      Check (R = Ok and then N = 1 and then Buffer (41) = 'x');
      Close (A, R);
      Close (L, R);
      Check (Reclaimed (A) and then Reclaimed (B) and then Reclaimed (L));
      Clocks.Monotonic (Now, R);
      Connect (A, Target, Deadline (Now, 2000), R);
      Check (R = Connection_Refused and then Reclaimed (A));
   end Exchange;
begin
   Exchange (Internet (Parse ("127.0.0.1").Value, 0));
   Exchange (Internet (Parse ("::1").Value, 0));
   Exchange (Local ("stream.sock"));
end Test_Streams;
