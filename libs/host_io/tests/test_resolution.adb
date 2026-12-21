with Host_IO;            use Host_IO;
with Host_IO.Sockets;    use Host_IO.Sockets;
with Host_IO.Resolution; use Host_IO.Resolution;
with Network_Addresses;  use Network_Addresses;
with Test_Checks;        use Test_Checks;

procedure Test_Resolution is
   A : Results (101 .. 108);
   N : Natural;
   R : Status;
begin
   Lookup ("127.0.0.1", "65535", UDP, A, N, R);
   Check
     (R = Ok
      and then N = 1
      and then A (101) = Internet (Parse ("127.0.0.1").Value, 65535));
   Lookup ("::1", "0", TCP, A, N, R);
   Check
     (R = Ok
      and then N = 1
      and then A (101) = Internet (Parse ("::1").Value, 0));
   Lookup ("localhost", "http", TCP, A, N, R);
   Check
     (R = Ok
      and then N >= 1
      and then (for all I in 101 .. 100 + N => Port_Number (A (I)) = 80));
   Lookup ("localhost", "http", TCP, A (101 .. 101), N, R);
   Check
     (R in Ok | No_Space and then N = 1 and then Port_Number (A (101)) = 80);
   Lookup ("::1", "0", TCP, A (101 .. 100), N, R);
   Check (R = No_Space and then N = 0);
   Lookup ("127.0.0.1", "65536", UDP, A, N, R);
   Check (R = Invalid_Name and then N = 0);
   Lookup ("127.0.0.1" & ASCII.NUL, "80", UDP, A, N, R);
   Check (R = Invalid_Name and then N = 0);
   Lookup ("127.0.0.1", "no-such-spark-service", TCP, A, N, R);
   Check (R = Missing and then N = 0);
   Lookup ((1 .. 1025 => 'a'), "80", TCP, A, N, R);
   Check (R = Limit_Exceeded and then N = 0);
end Test_Resolution;
