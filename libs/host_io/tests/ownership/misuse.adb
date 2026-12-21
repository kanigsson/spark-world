with Host_IO.Sockets.Streams;
with Host_IO.Sockets.Datagrams;
with Host_IO.Polling;
with Host_IO.Processes;
with Host_IO.Pipes;
with Host_IO.Files.Locks;
with Host_IO.Directories;
with Host_IO;       use Host_IO;
with Host_IO.Files; use Host_IO.Files;

--  Negative proof fixtures. Never run this code.

procedure Misuse (Path : String; Scenario : Positive) with SPARK_Mode is
   package ST renames Sockets.Streams;
   package DG renames Sockets.Datagrams;
   Target   : constant Sockets.Endpoint := Sockets.Local ("owner.sock");
   Listener : ST.Listener; -- EXPECT leak
   Client   : ST.Stream; -- EXPECT leak
   Packet   : DG.Datagram; -- EXPECT leak
   F        : File; -- EXPECT leak
   D        : Host_IO.Directories.Cursor; -- EXPECT leak
   L        : Locks.Lock; -- EXPECT leak
   A        : Pipe_End; -- EXPECT leak
   B        : Pipe_End; -- EXPECT leak
   P        : Processes.Child; -- EXPECT leak
   Finish   : Processes.Outcome;
   Args     : Processes.Vector (1);
   R        : Status;
   M        : Mode;
   N        : Natural;
begin
   DG.Bind (Packet, Target, R);
   if R = Ok and then Scenario = 5 then
      DG.Close (Packet, R);
      DG.Send_To (Packet, Target, "", R); -- EXPECT precondition

   end if;
   ST.Listen (Listener, Target, R);
   if R = Ok and then Scenario = 6 then
      ST.Close (Listener, R);
      ST.Close (Listener, R); -- EXPECT precondition

   end if;
   ST.Connect (Client, Target, Polling.Instant'Last, R);
   if R = Ok and then Scenario = 7 then
      ST.Shutdown_Write (Client, R);
      if R = Ok then
         ST.Write (Client, "x", N, R); -- EXPECT precondition

      end if;
      ST.Close (Client, R);
   end if;
   Processes.Spawn (P, Path, Args, R);
   if R = Ok and then Scenario = 1 then
      Processes.Wait (P, Finish);
      Processes.Wait (P, Finish); -- EXPECT precondition
   elsif R = Ok then
      --  Even a successful kill leaves a wait obligation.
      Processes.Kill (P, R);
   end if;
   Pipes.Open (A, B, R);
   if R = Ok and then Scenario = 2 then
      Pipes.Write (A, "x", N, R); -- EXPECT precondition
   elsif R = Ok and then Scenario = 3 then
      Pipes.Close (B, R);
      Pipes.Close (B, R); -- EXPECT precondition
   end if;
   Locks.Acquire (L, Path, Locks.Shared, R);
   if R = Ok and then Scenario = 4 then
      Locks.Release (L, R);
      Locks.Release (L, R); -- EXPECT precondition

   end if;
   Host_IO.Directories.Open (D, Path, R);
   Open (F, Path, Read_Only, R);
   if R = Ok then
      case Scenario is
         when 1      =>
            return;

         when 2      =>
            Open (F, Path, Write_Only, R); -- EXPECT precondition

         when 3      =>
            Close (F, R);
            Close (F, R); -- EXPECT precondition

         when others =>
            Close (F, R);
            M := Access_Mode (F); -- EXPECT precondition
      end case;
   end if;
end Misuse;
