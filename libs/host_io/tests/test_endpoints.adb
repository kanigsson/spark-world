with Host_IO.Sockets;   use Host_IO.Sockets;
with Network_Addresses; use Network_Addresses;
with Test_Checks;       use Test_Checks;
with Interfaces;

procedure Test_Endpoints is
   use type Interfaces.Unsigned_32;
   V4 : constant Endpoint := Internet (Parse ("127.0.0.1").Value, 65535);
   V6 : constant Endpoint := Internet (Parse ("fe80::1").Value, 80, 7);
   P  : constant String (22 .. 128) := [others => 'a'];
begin
   Check
     (Kind (V4) = IP4
      and then Port_Number (V4) = 65535
      and then Image (IP (V4)) = "127.0.0.1");
   Check
     (Kind (V6) = IP6
      and then Scope (V6) = 7
      and then IP (V6) = Parse ("fe80::1").Value);
   Check (Named (Local (P)) and then Path (Local (P)) = P);
end Test_Endpoints;
