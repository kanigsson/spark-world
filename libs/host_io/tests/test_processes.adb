with Host_IO.Pipes;
with Host_IO;           use Host_IO;
with Host_IO.Processes; use Host_IO.Processes;
with Test_Checks;       use Test_Checks;

procedure Test_Processes is
   V                : Vector (5);
   Top              : constant String (Integer'Last - 2 .. Integer'Last) :=
     "a b";
   R                : Status;
   P, Other         : Child;
   Args, Env, Sleep : Vector (128);
   Done             : Outcome;
   A, B, Empty      : Pipe_End;
   N                : Natural;
   Data             : String (1 .. 32) := [others => ASCII.NUL];
begin
   Append (V, "", R);
   Check (R = Ok and then Used (V) = 1);
   Append (V, "a" & ASCII.NUL, R);
   Check (R = Invalid_Name and then Used (V) = 1);
   Append (V, Top, R);
   Check (R = Ok and then Used (V) = 5);
   Append (V, "", R);
   Check (R = No_Space and then Used (V) = 5);
   Spawn (P, "/not-a-host-test-command", V, R);
   Check (R = Missing and then Reclaimed (P));
   Spawn (P, "x" & ASCII.NUL, V, R);
   Check (R = Invalid_Name and then Reclaimed (P));
   Spawn (P, "/bin/true", V, R, Directory => "missing");
   Check (R = Missing and then Reclaimed (P));
   Spawn (P, "/bin/true", V, R, Environment => V);
   Check (R = Invalid_Name and then Reclaimed (P));
   Append (Args, "-c", R);
   Append
     (Args,
      "test -d sub && test -z ""$1"" && printf '%s' ""$VAR/$2""; exit 17",
      R);
   Append (Args, "sh", R);
   Append (Args, "", R);
   Append (Args, "a $b", R);
   Append (Env, "VAR=x y", R);
   Pipes.Open (A, B, R);
   Spawn (P, "/bin/sh", Args, Empty, B, Empty, R, "tree", Env);
   Check (R = Ok);
   Pipes.Close (B, R);
   Wait (P, Done);
   Check (Reclaimed (P) and then Done = (Exited, 17));
   Pipes.Read (A, Data, N, R);
   Check (R = Ok and then Data (1 .. N) = "x y/a $b");
   Pipes.Close (A, R);
   Append (Sleep, "30", R);
   Spawn (P, "sleep", Sleep, R, New_Group => True);
   Check (R = Ok);
   Spawn (Other, "/bin/true", V, R);
   Check (R = Ok);
   Wait (Other, Done);
   Check (Reclaimed (Other) and then Done = (Exited, 0));
   Wait (P, Done, Blocking => False);
   Check (Done.State = Running and then not Reclaimed (P));
   Kill (P, R);
   Check (R = Ok and then not Reclaimed (P));
   Wait (P, Done);
   Check (Reclaimed (P) and then Done = (Signalled, 9));
end Test_Processes;
