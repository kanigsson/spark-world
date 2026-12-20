with Host_IO;       use Host_IO;
with Host_IO.Pipes; use Host_IO.Pipes;
with Test_Checks;   use Test_Checks;

procedure Test_Pipes is
   A, B : Pipe_End;
   R    : Status;
   N    : Natural;
   Data : String (Integer'Last - 3 .. Integer'Last) := "####";
begin
   Open (A, B, R, Nonblocking_Read => True);
   Check (R = Ok and then Side (A) = Reading and then Side (B) = Writing);
   Read (A, Data, N, R);
   Check (R = Would_Block and then N = 0 and then Data = "####");
   Write (B, "x" & ASCII.NUL, N, R);
   Check (R = Ok and then N = 2);
   Close (B, R);
   Check (R = Ok and then Reclaimed (B));
   Read (A, Data, N, R);
   Check (R = Ok and then N = 2 and then Data = "x" & ASCII.NUL & "##");
   Read (A, Data, N, R);
   Check (R = End_Of_Input and then N = 0);
   Close (A, R);
   Open (A, B, R);
   Close (A, R);
   Write (B, "x", N, R);
   Check (R = Broken_Pipe and then N = 0);
   Close (B, R);
   Check (R = Ok);
end Test_Pipes;
