with Byte_IO;
with Host_IO.Sockets;

package Host_IO.Resolution
  with SPARK_Mode
is
   type Transport is (TCP, UDP);
   use type Sockets.Domain;
   function Is_Internet (Value : Sockets.Endpoint) return Boolean
   is (Sockets.Kind (Value) /= Sockets.Unix_Domain);
   type Results is array (Positive range <>) of Sockets.Endpoint
   with Convention => C;
   --  Synchronous system lookup. Ok and No_Space return the first Count
   --  entries in resolver order. No_Space means there were more.
   procedure Lookup
     (Host, Service : String;
      Protocol      : Transport;
      Matches       : out Results;
      Count         : out Natural;
      Result        : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Matches'Length <= 64,
     Post   =>
       Count <= Matches'Length
       and then (case Result is
                   when Ok       => Count > 0,
                   when No_Space => Count = Matches'Length,
                   when others   => Count = 0)
       and then (for all I in Matches'Range =>
                   (if I - Matches'First < Count
                    then Is_Internet (Matches (I))));
end Host_IO.Resolution;
