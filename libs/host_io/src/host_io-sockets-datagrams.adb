package body Host_IO.Sockets.Datagrams
  with SPARK_Mode
is
   procedure Close (S : in out Datagram; Result : out Status) is
   begin
      Release (S.H, Result);
   end Close;
   procedure Local_Address
     (S : Datagram; Value : out Endpoint; Result : out Status) is
   begin
      Bound (S.H, Value, Result);
   end Local_Address;
   procedure Watch (S : Datagram; Way : Direction; Item : out Poll_Request) is
   begin
      Select_FD (S.H, Way, Item);
   end Watch;

   procedure Raw_Send
     (FD     : Integer;
      Target : Endpoint;
      Data   : String;
      Length : Integer;
      Error  : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket_send",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               => FD >= 0 and then Length = Data'Length;
   procedure Raw_Receive
     (FD       : Integer;
      Buffer   : in out String;
      Length   : Integer;
      Peer     : out Endpoint;
      N, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket_receive",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               => FD >= 0 and then Length = Buffer'Length,
     Post              =>
       (Static =>
          N >= 0
          and then (if Error not in 0 | 36 | 97 then N = 0)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First >= N
                       then Buffer (K) = Buffer'Old (K))));
   procedure Bind
     (S       : in out Datagram;
      Target  : Endpoint;
      Result  : out Status;
      Options : Bind_Options := (others => <>))
   is
      Pending : Boolean;
   begin
      Start (S.H, Target, Messages, Options, 1, Pending, Result);
      pragma Assert (not Pending);
   end Bind;
   procedure Send_To
     (S : Datagram; Target : Endpoint; Data : String; Result : out Status)
   is
      Error : Integer;
   begin
      Raw_Send (Handles.Value (S.H), Target, Data, Data'Length, Error);
      Result := Decode (Error);
   end Send_To;
   procedure Receive_From
     (S           : Datagram;
      Buffer      : in out String;
      Peer        : out Endpoint;
      Count, Size : out Natural;
      Result      : out Status)
   is
      N, Error : Integer;
   begin
      Raw_Receive (Handles.Value (S.H), Buffer, Buffer'Length, Peer, N, Error);
      Size := N;
      Count := Natural'Min (Size, Buffer'Length);
      Result :=
        (if Error = 0 and then Size > Count
         then Truncated
         else Decode (Error));
   end Receive_From;
end Host_IO.Sockets.Datagrams;
