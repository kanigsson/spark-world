with Host_IO.Processes;
with Host_IO;       use Host_IO;
with Host_IO.Files; use Host_IO.Files;

procedure Proper_Use (Path : String; Result : out Status) with SPARK_Mode is
   use type Processes.Child_State;
   F      : File;
   P      : Processes.Child;
   Finish : Processes.Outcome;
   Args   : Processes.Vector (1);
begin
   Processes.Spawn (P, Path, Args, Result);
   if Result = Ok then
      Processes.Wait (P, Finish, Blocking => False);
      if Finish.State = Processes.Running then
         Processes.Wait (P, Finish);
      end if;
      pragma Assert (Finish.State /= Processes.Running);
   end if;
   pragma Assert (Processes.Reclaimed (P));
   Open (F, Path, Read_Only, Result);
   if Result = Ok then
      pragma Assert (Access_Mode (F) = Read_Only);
      Close (F, Result);
   end if;
   pragma Assert (Reclaimed (F));
end Proper_Use;
