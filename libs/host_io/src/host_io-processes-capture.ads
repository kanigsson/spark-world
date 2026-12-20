with Host_IO.Clocks;

package Host_IO.Processes.Capture
  with SPARK_Mode
is
   type Report is record
      Result                             : Status := Ok;
      Finish                             : Outcome;
      Sent, Received, Diagnostics        : Natural := 0;
      Output_Truncated, Errors_Truncated : Boolean := False;
   end record;

   --  Keep the prefix of each stream. Unless Stop_On_Overflow is set,
   --  continue draining even a full buffer. A nonzero exit is a child
   --  outcome, independent of the transport status.
   procedure Run
     (Program          : String;
      Args             : Vector;
      Input            : String;
      Output, Errors   : in out String;
      Timeout_MS       : Natural;
      Summary          : out Report;
      Directory        : String := "";
      Environment      : Vector := Inherited;
      Inherit_Errors   : Boolean := False;
      Stop_On_Overflow : Boolean := False)
   with
     Global =>
       (Input => (Process.Context, Clocks.Sources), In_Out => Byte_IO.Streams),
     Post   =>
       (Static =>
          Summary.Sent <= Input'Length
          and then Summary.Received <= Output'Length
          and then Summary.Diagnostics <= Errors'Length
          and then Summary.Finish.State /= Running
          and then (if Summary.Output_Truncated
                    then Summary.Received = Output'Length)
          and then (if Summary.Errors_Truncated
                    then Summary.Diagnostics = Errors'Length)
          and then (if Inherit_Errors
                    then
                      Summary.Diagnostics = 0
                      and then not Summary.Errors_Truncated)
          and then (if Summary.Result = Ok
                    then
                      Summary.Finish.State in Exited | Signalled
                      and then Summary.Sent = Input'Length
                      and then not Summary.Output_Truncated
                      and then not Summary.Errors_Truncated)
          and then (for all K in Output'Range =>
                      (if K - Output'First >= Summary.Received
                       then Output (K) = Output'Old (K)))
          and then (for all K in Errors'Range =>
                      (if K - Errors'First >= Summary.Diagnostics
                       then Errors (K) = Errors'Old (K))));
end Host_IO.Processes.Capture;
