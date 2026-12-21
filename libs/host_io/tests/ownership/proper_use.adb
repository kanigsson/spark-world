with Host_IO.Sockets.Streams;
with Host_IO.Sockets.Datagrams;
with Host_IO.Polling;
with Host_IO.Processes;
with Host_IO;       use Host_IO;
with Host_IO.Files; use Host_IO.Files;

procedure Proper_Use (Path : String; Result : out Status) with SPARK_Mode is
   use type Processes.Child_State;
   package ST renames Sockets.Streams;
   package DG renames Sockets.Datagrams;
   Target      : constant Sockets.Endpoint := Sockets.Local ("owner.sock");
   Listener    : ST.Listener;
   Client      : ST.Stream;
   Packet      : DG.Datagram;
   F           : File;
   P           : Processes.Child;
   Finish      : Processes.Outcome;
   Args        : Processes.Vector (1);
   Unused_Peer : Sockets.Endpoint;
   Flags       : Polling.Flags (1 .. 1);
   Items       : Polling.Requests (Flags'Range);
begin
   DG.Bind (Packet, Sockets.Local ("packet.sock"), Result);
   if Result = Ok then
      DG.Close (Packet, Result);
   end if;
   pragma Assert (DG.Reclaimed (Packet));
   if Result /= Ok then
      return;
   end if;
   ST.Listen (Listener, Target, Result);
   if Result = Ok then
      ST.Watch (Listener, Items (1));
      pragma Assert (Selected (Items (1)));
      Polling.Wait (Items, 0, Flags, Result);
      pragma Assert (not Selected (Items (1)));
      if Result = Ok and then Flags (1) then
         ST.Accept_Connection (Listener, Client, Unused_Peer, Result);
         if Result = Ok then
            ST.Shutdown_Write (Client, Result);
            pragma Assert (ST.Writable (Client) = (Result /= Ok));
            ST.Close (Client, Result);
            pragma Assert (ST.Reclaimed (Client));
         end if;
      end if;
      declare
         Closed : Status;
      begin
         ST.Close (Listener, Closed);
         if Closed /= Ok then
            Result := Closed;
         end if;
      end;
   end if;
   pragma Assert (ST.Reclaimed (Listener));
   if Result /= Ok then
      return;
   end if;
   Processes.Spawn (P, Path, Args, Result);
   if Result = Ok then
      Processes.Wait (P, Finish, Blocking => False);
      if Finish.State = Processes.Running then
         Processes.Wait (P, Finish);
      end if;
      pragma Assert (Finish.State /= Processes.Running);
   end if;
   pragma Assert (Processes.Reclaimed (P));
   Open (F, Path, Read_Only, Result);
   if Result = Ok then
      pragma Assert (Access_Mode (F) = Read_Only);
      Close (F, Result);
   end if;
   pragma Assert (Reclaimed (F));
end Proper_Use;
