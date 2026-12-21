with Host_IO.Files;
with Host_IO;         use Host_IO;
with Host_IO.Pipes;
with Host_IO.Polling; use Host_IO.Polling;
with Test_Checks;     use Test_Checks;

procedure Test_Polling is
   A, B, Empty : Pipe_End;
   R           : Status;
   E           : Ready;
   N           : Natural;
   F           : Files.File;
   Active      : Flags (61 .. 64);
   procedure Choose (I : Slot; Item : out Poll_Request) is
   begin
      case I is
         when 61     =>
            Watch (A, Item);

         when 62     =>
            Watch (B, Item);

         when 63     =>
            Files.Watch (F, Reading, Item);

         when others =>
            Watch (Standard_Output, Item);
      end case;
   end Choose;
begin
   Check (Deadline (Instant'Last - 2, 3) = Instant'Last);
   Check (Remaining (42, Deadline (42, 350)) = 350);
   Check (Remaining (43, 42) = 0 and then Remaining (42, 42) = 0);
   Check (Remaining (0, Instant'Last) = Natural'Last);
   Pipes.Open (A, B, R);
   Files.Open (F, "sample", Files.Read_Only, R);
   Wait (Choose'Access, 0, Active, R);
   Check (R = Ok and then Active = (False, True, True, True));
   Files.Close (F, R);
   Wait (Empty, A, Empty, 1, E, R);
   Check (R = Timed_Out and then E = None);
   Wait (B, A, Empty, 0, E, R);
   Check (R = Ok and then E = (True, False, False));
   Pipes.Write (B, "x", N, R);
   Wait (B, A, Empty, 0, E, R);
   Check (R = Ok and then E = (True, True, False));
   Pipes.Close (B, R);
   Wait (B, Empty, A, 0, E, R);
   Check (R = Ok and then E = (False, False, True));
   Pipes.Close (A, R);
end Test_Polling;
