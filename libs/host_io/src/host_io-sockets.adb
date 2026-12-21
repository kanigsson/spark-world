with Host_IO.Linux;

package body Host_IO.Sockets
  with SPARK_Mode
is
   function Internet
     (Host : Address; Number : Port; Zone : Scope_Id := 0) return Endpoint
   is
      E : Endpoint;
   begin
      E.Number := Number;
      E.Zone := Zone;
      case Host.Kind is
         when IPv4 =>
            E.Data (1 .. 4) := Host.V4;

         when IPv6 =>
            E.Form := IP6;
            E.Data (1 .. 16) := Host.V6;
      end case;
      return E;
   end Internet;

   function Local (Name : String) return Endpoint is
      E : Endpoint;
   begin
      E.Form := Unix_Domain;
      E.Length := Name'Length;
      E.Data (1 .. E.Length) := Name;
      return E;
   end Local;

   function Decode (Error : Integer) return Status
   is (case Error is
         when 4         => Interrupted,
         when 11        => Would_Block,
         when 32        => Broken_Pipe,
         when 90        => Limit_Exceeded,
         when 98        => Address_In_Use,
         when 101 | 113 => Unreachable,
         when 104       => Connection_Reset,
         when 110       => Timed_Out,
         when 111       => Connection_Refused,
         when others    => Linux.Decode (Error));

   procedure Raw_Close (FD : Integer; Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_close",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               => FD >= 0;

   procedure Release (H : in out Handles.Owner; Result : out Status) is
      Error : Integer;
   begin
      Raw_Close (Handles.Value (H), Error);
      Handles.Invalidate (H);
      Result := Decode (Error);
   end Release;

   procedure Raw_Open
     (Form, Datagram, Reuse, Only_6 : Integer; FD, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Post              => (if Error = 0 then FD >= 3 else FD = -1);
   procedure Raw_Start
     (FD          : Integer;
      Target      : Endpoint;
      Op, Backlog : Integer;
      Error       : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket_start",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               => FD >= 0;

   procedure Start
     (H       : in out Handles.Owner;
      Target  : Endpoint;
      Op      : Operation;
      Options : Bind_Options;
      Backlog : Positive;
      Pending : out Boolean;
      Result  : out Status)
   is
      FD, Error : Integer;
      Ignored   : Status;
   begin
      Pending := False;
      Raw_Open
        (Domain'Pos (Kind (Target)),
         Boolean'Pos (Op = Messages),
         Boolean'Pos (Options.Reuse_Address),
         Boolean'Pos (Options.IPv6_Only),
         FD,
         Error);
      Handles.Bind (H, FD);
      if Error = 0 then
         Raw_Start (FD, Target, Operation'Pos (Op), Backlog, Error);
         if Op = Client and then Error = 115 then
            -- EINPROGRESS
            Pending := True;
            Error := 0;
         elsif Error /= 0 then
            Release (H, Ignored);
         end if;
      end if;
      Result := Decode (Error);
   end Start;

   procedure Raw_Bound
     (FD : Integer; Value : out Endpoint; Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_socket_bound",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               => FD >= 0;
   procedure Bound
     (H : Handles.Owner; Value : out Endpoint; Result : out Status)
   is
      Error : Integer;
   begin
      Raw_Bound (Handles.Value (H), Value, Error);
      Result := Decode (Error);
   end Bound;

   procedure Select_FD
     (H : Handles.Owner; Way : Direction; Item : out Poll_Request) is
   begin
      Item.FD := Handles.Value (H);
      Item.Way := Way;
   end Select_FD;
end Host_IO.Sockets;
