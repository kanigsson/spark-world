with Host_IO.Clocks;
with Host_IO.Polling;

package Host_IO.Sockets.Streams
  with SPARK_Mode
is
   type Listener is limited private
   with
     Default_Initial_Condition => Reclaimed (Listener),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");
   function Reclaimed (S : Listener) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");
   procedure Close (S : in out Listener; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (S),
     Post   => Reclaimed (S);
   procedure Local_Address
     (S : Listener; Value : out Endpoint; Result : out Status)
   with Global => (In_Out => Byte_IO.Streams), Pre => not Reclaimed (S);
   procedure Watch (S : Listener; Item : out Poll_Request)
   with Global => null, Pre => not Reclaimed (S), Post => Selected (Item);

   type Stream is limited private
   with
     Default_Initial_Condition => Reclaimed (Stream),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");
   function Reclaimed (S : Stream) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");
   procedure Close (S : in out Stream; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (S),
     Post   => Reclaimed (S);
   procedure Local_Address
     (S : Stream; Value : out Endpoint; Result : out Status)
   with Global => (In_Out => Byte_IO.Streams), Pre => not Reclaimed (S);
   procedure Watch (S : Stream; Way : Direction; Item : out Poll_Request)
   with Global => null, Pre => not Reclaimed (S), Post => Selected (Item);

   function Writable (S : Stream) return Boolean
   with Global => null, Pre => not Reclaimed (S);
   procedure Listen
     (S       : in out Listener;
      Target  : Endpoint;
      Result  : out Status;
      Backlog : Positive := 128;
      Options : Bind_Options := (others => <>))
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (S) and then Named (Target),
     Post   => Reclaimed (S) = (Result /= Ok);

   --  Only publish a stream once connection establishment has completed.
   procedure Connect
     (S          : in out Stream;
      Target     : Endpoint;
      Until_Time : Polling.Instant;
      Result     : out Status)
   with
     Global => (Input => Clocks.Sources, In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (S) and then Named (Target),
     Post   =>
       Reclaimed (S) = (Result /= Ok)
       and then (if Result = Ok then Writable (S));

   procedure Accept_Connection
     (Server : Listener;
      S      : in out Stream;
      Peer   : out Endpoint;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (Server) and then Reclaimed (S),
     Post   =>
       Reclaimed (S) = (Result /= Ok)
       and then (if Result = Ok then Writable (S));

   procedure Read
     (S      : Stream;
      Buffer : in out String;
      Count  : out Natural;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (S) and then Buffer'Length > 0,
     Post   =>
       (Static =>
          Count <= Buffer'Length
          and then (Count > 0) = (Result = Ok)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First >= Count
                       then Buffer (K) = Buffer'Old (K))));
   procedure Write
     (S : Stream; Data : String; Count : out Natural; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       not Reclaimed (S) and then Writable (S) and then Data'Length > 0,
     Post   => Count <= Data'Length and then (Count > 0) = (Result = Ok);
   procedure Shutdown_Write (S : in out Stream; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (S) and then Writable (S),
     Post   => not Reclaimed (S) and then Writable (S) = (Result /= Ok);
   --  Absolute monotonic deadlines. A failed transfer still reports the
   --  completed prefix. An empty transfer succeeds without waiting.
   procedure Accept_Until
     (Server     : Listener;
      S          : in out Stream;
      Peer       : out Endpoint;
      Until_Time : Polling.Instant;
      Result     : out Status)
   with
     Global => (Input => Clocks.Sources, In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (Server) and then Reclaimed (S),
     Post   =>
       Reclaimed (S) = (Result /= Ok)
       and then (if Result = Ok then Writable (S));
   procedure Read_Exact_Until
     (S          : Stream;
      Buffer     : in out String;
      Until_Time : Polling.Instant;
      Count      : out Natural;
      Result     : out Status)
   with
     Global => (Input => Clocks.Sources, In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (S),
     Post   =>
       (Static =>
          Count <= Buffer'Length
          and then (Result = Ok) = (Count = Buffer'Length)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First >= Count
                       then Buffer (K) = Buffer'Old (K))));
   procedure Write_All_Until
     (S          : Stream;
      Data       : String;
      Until_Time : Polling.Instant;
      Count      : out Natural;
      Result     : out Status)
   with
     Global => (Input => Clocks.Sources, In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (S) and then Writable (S),
     Post   =>
       Count <= Data'Length and then (Result = Ok) = (Count = Data'Length);
private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   type Listener is limited record
      H : Handles.Owner;
   end record;
   type Stream is limited record
      H         : Handles.Owner;
      Can_Write : Boolean := False;
   end record;
   function Reclaimed (S : Listener) return Boolean
   is (Handles.Released (S.H));
   function Reclaimed (S : Stream) return Boolean
   is (Handles.Released (S.H));
   function Writable (S : Stream) return Boolean
   is (S.Can_Write);
end Host_IO.Sockets.Streams;
