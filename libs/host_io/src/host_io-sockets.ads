with Byte_IO;
with Interfaces;
with Network_Addresses; use Network_Addresses;
private with Host_IO_Owners;

package Host_IO.Sockets
  with SPARK_Mode
is
   type Domain is (IP4, IP6, Unix_Domain);
   for Domain'Size use 32;
   subtype Scope_Id is Interfaces.Unsigned_32;
   use type Scope_Id;
   type Endpoint is private;

   function Kind (E : Endpoint) return Domain;
   function IP (E : Endpoint) return Address
   with
     Pre  => Kind (E) /= Unix_Domain,
     Post => IP'Result.Kind = (if Kind (E) = IP4 then IPv4 else IPv6);
   function Port_Number (E : Endpoint) return Port
   with Pre => Kind (E) /= Unix_Domain;
   function Scope (E : Endpoint) return Scope_Id
   with Pre => Kind (E) = IP6;
   function Internet
     (Host : Address; Number : Port; Zone : Scope_Id := 0) return Endpoint
   with
     Pre  => Host.Kind = IPv6 or else Zone = 0,
     Post =>
       Kind (Internet'Result) = (if Host.Kind = IPv4 then IP4 else IP6)
       and then IP (Internet'Result) = Host
       and then Port_Number (Internet'Result) = Number
       and then (if Host.Kind = IPv6 then Scope (Internet'Result) = Zone);

   --  Empty paths identify unnamed peers. Only filesystem names are
   --  supported for outbound operations. The caller owns path cleanup.
   function Path (E : Endpoint) return String
   with Pre => Kind (E) = Unix_Domain, Post => Path'Result'Length <= 107;
   function Local (Name : String) return Endpoint
   with
     Pre  => Valid_Name (Name) and then Name'Length <= 107,
     Post =>
       Kind (Local'Result) = Unix_Domain and then Path (Local'Result) = Name;
   function Named (E : Endpoint) return Boolean
   is (Kind (E) /= Unix_Domain or else Path (E)'Length > 0);

   type Bind_Options is record
      Reuse_Address : Boolean := False;
      IPv6_Only     : Boolean := True;
   end record;
private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   --  host_sockets.c uses this counted, zero-padded representation.
   type Endpoint is record
      Form   : Domain := IP4;
      Length : Integer range 0 .. 107 := 0;
      Number : Port := 0;
      Zone   : Scope_Id := 0;
      Data   : String (1 .. 108) := [others => ASCII.NUL];
   end record
   with Convention => C;
   function Kind (E : Endpoint) return Domain
   is (E.Form);
   function IP (E : Endpoint) return Address
   is (if E.Form = IP4
       then (IPv4, E.Data (1 .. 4))
       else (IPv6, E.Data (1 .. 16)));
   function Port_Number (E : Endpoint) return Port
   is (E.Number);
   function Scope (E : Endpoint) return Scope_Id
   is (E.Zone);
   function Path (E : Endpoint) return String
   is (E.Data (1 .. E.Length));

   subtype Descriptor is Integer range -1 .. Integer'Last;
   package Handles is new Host_IO_Owners (Descriptor, -1);
   function Decode (Error : Integer) return Status
   with
     Post =>
       (Decode'Result = Ok) = (Error = 0)
       and then Decode'Result not in End_Of_Input | Truncated
       and then (Decode'Result = Interrupted) = (Error = 4)
       and then (Decode'Result = Would_Block) = (Error = 11);
   procedure Release (H : in out Handles.Owner; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Handles.Released (H),
     Post   => Handles.Released (H);
   type Operation is (Server, Client, Messages);
   procedure Start
     (H       : in out Handles.Owner;
      Target  : Endpoint;
      Op      : Operation;
      Options : Bind_Options;
      Backlog : Positive;
      Pending : out Boolean;
      Result  : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Handles.Released (H) and then Named (Target),
     Post   =>
       Handles.Released (H) = (Result /= Ok)
       and then (if Pending then Op = Client and then Result = Ok);
   procedure Bound
     (H : Handles.Owner; Value : out Endpoint; Result : out Status)
   with Global => (In_Out => Byte_IO.Streams), Pre => not Handles.Released (H);
   procedure Select_FD
     (H : Handles.Owner; Way : Direction; Item : out Poll_Request)
   with
     Global => null,
     Pre    => not Handles.Released (H),
     Post   => Selected (Item);
end Host_IO.Sockets;
