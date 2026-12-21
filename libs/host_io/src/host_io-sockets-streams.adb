with Host_IO.Poll_Core;

package body Host_IO.Sockets.Streams
  with SPARK_Mode
is
   procedure Close (S : in out Listener; Result : out Status) is
   begin
      Release (S.H, Result);
   end Close;
   procedure Local_Address
     (S : Listener; Value : out Endpoint; Result : out Status) is
   begin
      Bound (S.H, Value, Result);
   end Local_Address;
   procedure Watch (S : Listener; Item : out Poll_Request) is
   begin
      Select_FD (S.H, Reading, Item);
   end Watch;

   procedure Close (S : in out Stream; Result : out Status) is
   begin
      Release (S.H, Result);
   end Close;
   procedure Local_Address
     (S : Stream; Value : out Endpoint; Result : out Status) is
   begin
      Bound (S.H, Value, Result);
   end Local_Address;
   procedure Watch (S : Stream; Way : Direction; Item : out Poll_Request) is
   begin
      Select_FD (S.H, Way, Item);
   end Watch;

   procedure Raw_Finish (FD : Integer; Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket_finish",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               => FD >= 0;
   procedure Raw_Accept
     (FD : Integer; Peer : out Endpoint; New_FD, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket_accept",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               => FD >= 0,
     Post              =>
       (if Error = 0 then New_FD >= 3 and then New_FD /= FD else New_FD = -1);
   procedure Raw_Shutdown (FD : Integer; Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket_shutdown",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               => FD >= 0;
   procedure Raw_Read
     (FD       : Integer;
      Buffer   : in out String;
      Size     : Integer;
      N, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket_read",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               =>
       FD >= 0 and then Size = Buffer'Length and then Size > 0,
     Post              =>
       (Static =>
          N in 0 .. Size
          and then (if Error /= 0 then N = 0)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First >= N
                       then Buffer (K) = Buffer'Old (K))));
   procedure Raw_Write
     (FD : Integer; Data : String; Size : Integer; N, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket_write",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               =>
       FD >= 0 and then Size = Data'Length and then Size > 0,
     Post              => N in 0 .. Size and then (if Error /= 0 then N = 0);

   procedure Listen
     (S       : in out Listener;
      Target  : Endpoint;
      Result  : out Status;
      Backlog : Positive := 128;
      Options : Bind_Options := (others => <>))
   is
      Pending : Boolean;
   begin
      Start (S.H, Target, Server, Options, Backlog, Pending, Result);
      pragma Assert (not Pending);
   end Listen;

   procedure Await
     (H          : Handles.Owner;
      Way        : Direction;
      Until_Time : Polling.Instant;
      Result     : out Status)
   with
     Global => (Input => Clocks.Sources, In_Out => Byte_IO.Streams),
     Pre    => not Handles.Released (H)
   is
      Active : Poll_Core.Numbers (1 .. 1);
      Now    : Polling.Instant;
      Millis : Natural;
   begin
      loop
         Clocks.Monotonic (Now, Result);
         exit when Result /= Ok;
         Millis := Polling.Remaining (Now, Until_Time);
         if Millis = 0 then
            Result := Timed_Out;
            return;
         end if;
         Poll_Core.Poll
           ([Handles.Value (H)],
            [Direction'Pos (Way)],
            Millis,
            Active,
            Result);
         pragma Assert ((Result = Ok) = (Active (1) /= 0));
         exit when Result not in Interrupted | Timed_Out;
      end loop;
   end Await;

   procedure Connect
     (S          : in out Stream;
      Target     : Endpoint;
      Until_Time : Polling.Instant;
      Result     : out Status)
   is
      Pending : Boolean;
      Error   : Integer;
      Ignored : Status;
      Now     : Polling.Instant;
   begin
      Clocks.Monotonic (Now, Result);
      if Result /= Ok then
         return;
      elsif Now >= Until_Time then
         Result := Timed_Out;
         return;
      end if;
      Start (S.H, Target, Client, (others => <>), 1, Pending, Result);
      if Pending then
         Await (S.H, Writing, Until_Time, Result);
         if Result = Ok then
            Raw_Finish (Handles.Value (S.H), Error);
            Result := Decode (Error);
         end if;
         if Result /= Ok then
            Release (S.H, Ignored);
         end if;
      end if;
      S.Can_Write := Result = Ok;
   end Connect;

   procedure Accept_Connection
     (Server : Listener;
      S      : in out Stream;
      Peer   : out Endpoint;
      Result : out Status)
   is
      FD, Error : Integer;
   begin
      Raw_Accept (Handles.Value (Server.H), Peer, FD, Error);
      Handles.Bind (S.H, FD);
      Result := Decode (Error);
      S.Can_Write := Result = Ok;
   end Accept_Connection;

   procedure Read
     (S      : Stream;
      Buffer : in out String;
      Count  : out Natural;
      Result : out Status)
   is
      N, Error : Integer;
   begin
      Raw_Read (Handles.Value (S.H), Buffer, Buffer'Length, N, Error);
      Count := N;
      Result :=
        (if Error = 0 and then N = 0 then End_Of_Input else Decode (Error));
   end Read;
   procedure Write
     (S : Stream; Data : String; Count : out Natural; Result : out Status)
   is
      N, Error : Integer;
   begin
      Raw_Write (Handles.Value (S.H), Data, Data'Length, N, Error);
      Count := N;
      Result :=
        (if Error = 0 and then N = 0 then IO_Error else Decode (Error));
   end Write;
   procedure Shutdown_Write (S : in out Stream; Result : out Status) is
      Error : Integer;
   begin
      Raw_Shutdown (Handles.Value (S.H), Error);
      Result := Decode (Error);
      S.Can_Write := Result /= Ok;
   end Shutdown_Write;

   procedure Accept_Until
     (Server     : Listener;
      S          : in out Stream;
      Peer       : out Endpoint;
      Until_Time : Polling.Instant;
      Result     : out Status) is
   begin
      Peer := (others => <>);
      loop
         pragma Loop_Invariant (Reclaimed (S));
         Await (Server.H, Reading, Until_Time, Result);
         exit when Result /= Ok;
         Accept_Connection (Server, S, Peer, Result);
         exit when Result not in Would_Block | Interrupted;
      end loop;
   end Accept_Until;

   procedure Read_Exact_Until
     (S          : Stream;
      Buffer     : in out String;
      Until_Time : Polling.Instant;
      Count      : out Natural;
      Result     : out Status)
   is
      N : Natural;
   begin
      Count := 0;
      Result := Ok;
      while Count < Buffer'Length loop
         pragma Loop_Invariant (Count < Buffer'Length);
         pragma
           Loop_Invariant
             (for all K in Buffer'Range =>
                (if K - Buffer'First >= Count
                 then Buffer (K) = Buffer'Loop_Entry (K)));
         Await (S.H, Reading, Until_Time, Result);
         exit when Result /= Ok;
         Read (S, Buffer (Buffer'First + Count .. Buffer'Last), N, Result);
         exit when Result not in Ok | Would_Block | Interrupted;
         Count := Count + N;
      end loop;
   end Read_Exact_Until;

   procedure Write_All_Until
     (S          : Stream;
      Data       : String;
      Until_Time : Polling.Instant;
      Count      : out Natural;
      Result     : out Status)
   is
      N : Natural;
   begin
      Count := 0;
      Result := Ok;
      while Count < Data'Length loop
         pragma Loop_Invariant (Count < Data'Length);
         Await (S.H, Writing, Until_Time, Result);
         exit when Result /= Ok;
         Write (S, Data (Data'First + Count .. Data'Last), N, Result);
         exit when Result not in Ok | Would_Block | Interrupted;
         Count := Count + N;
      end loop;
   end Write_All_Until;
end Host_IO.Sockets.Streams;
