with Host_IO;                   use Host_IO;
with Host_IO.Processes;         use Host_IO.Processes;
with Host_IO.Processes.Capture; use Host_IO.Processes.Capture;
with Test_Checks;               use Test_Checks;

procedure Test_Capture is
   R                           : Status;
   S                           : Capture.Report;
   Args, Slow, Too_Much, Early : Vector (256);
   In_Data                     : String (1 .. 196_608) := [others => 'z'];
   Out_Data                    : String (11 .. 393_226) := [others => '#'];
   Err_Data                    : String (1 .. 196_608) := [others => '#'];
   Tiny                        : String (Integer'Last - 2 .. Integer'Last) :=
     "###";
   Empty                       : String (1 .. 0);
begin
   Append (Args, "duplex.py", R);
   In_Data (1) := ASCII.NUL;
   Run ("/usr/bin/python3", Args, In_Data, Out_Data, Err_Data, 4000, S);
   Check (S.Result = Ok and then S.Finish = (Exited, 19));
   Check
     (S.Sent = In_Data'Length
      and then S.Received = Out_Data'Length
      and then S.Diagnostics = Err_Data'Length);
   Check
     ((for all C of Err_Data => C = 'e')
      and then (for all C of Out_Data (11 .. 196_618) => C = 'o'));
   Check (Out_Data (196_619 .. Out_Data'Last) = In_Data);
   Run ("/usr/bin/python3", Args, In_Data, Tiny, Empty, 4000, S);
   Check
     (S.Result = Limit_Exceeded
      and then S.Output_Truncated
      and then S.Errors_Truncated);
   Check
     (S.Finish = (Exited, 19)
      and then Tiny = "ooo"
      and then S.Sent = In_Data'Length);
   declare
      Short      : Vector (64);
      Error_Text : String (9 .. 13) := "#####";
   begin
      Append (Short, "-c", R);
      Append (Short, "printf y; printf no >&2", R);
      Run ("/bin/sh", Short, "", Tiny, Error_Text, 2000, S);
      Check (S.Result = Ok and then S.Received = 1 and then Tiny = "yoo");
      Check (S.Diagnostics = 2 and then Error_Text = "no###");
   end;
   Append (Slow, "-c", R);
   Append (Slow, "exec 1>&- 2>&-; exec sleep 30", R);
   Run ("/bin/sh", Slow, "", Tiny, Empty, 100, S);
   Check (S.Result = Timed_Out and then S.Finish = (Signalled, 9));
   Append (Too_Much, "-c", R);
   Append (Too_Much, "printf abcdef; exec sleep 30", R);
   Run
     ("/bin/sh", Too_Much, "", Tiny, Empty, 2000, S, Stop_On_Overflow => True);
   Check
     (S.Result = Limit_Exceeded
      and then S.Output_Truncated
      and then Tiny = "abc"
      and then S.Finish = (Signalled, 9));
   Append (Early, "-c", R);
   Append (Early, "exec 0<&-; printf yes", R);
   Run ("/bin/sh", Early, In_Data, Tiny, Empty, 2000, S);
   Check
     (S.Result = Broken_Pipe
      and then S.Sent < In_Data'Length
      and then Tiny = "yes"
      and then not S.Output_Truncated);
   Run ("./missing", Args, "", Tiny, Empty, 2000, S);
   Check (S.Result = Missing and then S.Finish.State = Lost);
end Test_Capture;
