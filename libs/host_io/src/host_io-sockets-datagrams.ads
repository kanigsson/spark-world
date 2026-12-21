package Host_IO.Sockets.Datagrams
  with SPARK_Mode
is
   type Datagram is limited private
   with
     Default_Initial_Condition => Reclaimed (Datagram),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");
   function Reclaimed (S : Datagram) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");
   procedure Close (S : in out Datagram; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (S),
     Post   => Reclaimed (S);
   procedure Local_Address
     (S : Datagram; Value : out Endpoint; Result : out Status)
   with Global => (In_Out => Byte_IO.Streams), Pre => not Reclaimed (S);
   procedure Watch (S : Datagram; Way : Direction; Item : out Poll_Request)
   with Global => null, Pre => not Reclaimed (S), Post => Selected (Item);

   procedure Bind
     (S       : in out Datagram;
      Target  : Endpoint;
      Result  : out Status;
      Options : Bind_Options := (others => <>))
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (S) and then Named (Target),
     Post   => Reclaimed (S) = (Result /= Ok);

   --  One message, including when Data is empty.
   procedure Send_To
     (S : Datagram; Target : Endpoint; Data : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (S) and then Named (Target);

   --  Size is the original message length. Count bytes were copied even
   --  if the peer name could not be represented (e.g. an abstract socket).
   --  Peer is usable only for Ok or Truncated.
   procedure Receive_From
     (S           : Datagram;
      Buffer      : in out String;
      Peer        : out Endpoint;
      Count, Size : out Natural;
      Result      : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (S),
     Post   =>
       (Static =>
          Count = Natural'Min (Size, Buffer'Length)
          and then (if Result in Ok | Truncated
                    then (Result = Truncated) = (Size > Count))
          and then (if Result in Interrupted | Would_Block then Size = 0)
          and then Result /= End_Of_Input
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First >= Count
                       then Buffer (K) = Buffer'Old (K))));
private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   type Datagram is limited record
      H : Handles.Owner;
   end record;
   function Reclaimed (S : Datagram) return Boolean
   is (Handles.Released (S.H));
end Host_IO.Sockets.Datagrams;
