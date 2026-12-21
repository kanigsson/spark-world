with Host_IO;                   use Host_IO;
with Host_IO.Polling;           use Host_IO.Polling;
with Host_IO.Sockets;           use Host_IO.Sockets;
with Host_IO.Sockets.Datagrams; use Host_IO.Sockets.Datagrams;
with Network_Addresses;         use Network_Addresses;
with Test_Checks;               use Test_Checks;

procedure Test_Datagrams is
   procedure Exchange (Left, Right : Endpoint) is
      A, B, Other          : Datagram;
      Source, Target, Peer : Endpoint;
      N, Size              : Natural;
      R                    : Status;
      Buffer               : String (21 .. 23) := [others => '#'];
      Active               : Flags (1 .. 2);
      procedure Choose (I : Slot; Item : out Poll_Request) is
      begin
         if I = 1 then
            Watch (A, Reading, Item);
         else
            Watch (B, Reading, Item);
         end if;
      end Choose;
   begin
      Bind (A, Left, R);
      Check (R = Ok);
      Bind (B, Right, R);
      Check (R = Ok);
      Local_Address (A, Source, R);
      Local_Address (B, Target, R);
      Bind (Other, Target, R);
      Check (R = Address_In_Use and then Reclaimed (Other));
      Receive_From (B, Buffer, Peer, N, Size, R);
      Check (R = Would_Block and then N = 0 and then Buffer = "###");
      Send_To (A, Target, "abcde", R);
      Check (R = Ok);
      Wait (Choose'Access, 1000, Active, R);
      Check (R = Ok and then Active = (False, True));
      Send_To (A, Target, "", R);
      Check (R = Ok);
      Receive_From (B, Buffer, Peer, N, Size, R);
      Check
        (R = Truncated
         and then N = 3
         and then Size = 5
         and then Buffer = "abc"
         and then Peer = Source);
      Receive_From (B, Buffer, Peer, N, Size, R);
      Check
        (R = Ok
         and then N = 0
         and then Size = 0
         and then Buffer = "abc"
         and then Peer = Source);
      Send_To (B, Peer, ASCII.NUL & "x", R);
      Receive_From (A, Buffer, Peer, N, Size, R);
      Check
        (R = Ok
         and then N = 2
         and then Size = 2
         and then Buffer = ASCII.NUL & "xc"
         and then Peer = Target);
      Send_To (B, Source, "x", R);
      Receive_From (A, Buffer (21 .. 20), Peer, N, Size, R);
      Check (R = Truncated and then Size = 1 and then N = 0);
      Close (A, R);
      Close (B, R);
      Check (Reclaimed (A) and then Reclaimed (B));
   end Exchange;
   V4 : constant Endpoint := Internet (Parse ("127.0.0.1").Value, 0);
   V6 : constant Endpoint := Internet (Parse ("::1").Value, 0);
begin
   Exchange (V4, V4);
   Exchange (V6, V6);
   Exchange (Local ("a.sock"), Local ("b.sock"));
end Test_Datagrams;
