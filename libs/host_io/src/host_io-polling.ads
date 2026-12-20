with Byte_IO;
with Host_IO.Clocks;

package Host_IO.Polling
  with SPARK_Mode
is
   subtype Instant is Clocks.Counter;
   function Deadline (Now : Instant; Milliseconds : Natural) return Instant
   is (if Instant'Last - Now < Instant (Milliseconds)
       then Instant'Last
       else Now + Instant (Milliseconds))
   with
     Post =>
       Deadline'Result >= Now
       and then Deadline'Result - Now <= Instant (Milliseconds);

   function Remaining (Now, Until_Time : Instant) return Natural
   is (if Now >= Until_Time
       then 0
       else Natural (Instant'Min (Instant (Natural'Last), Until_Time - Now)))
   with
     Post =>
       (Remaining'Result = 0) = (Now >= Until_Time)
       and then (if Now < Until_Time
                 then Instant (Remaining'Result) <= Until_Time - Now);

   type Ready is record
      Send, Receive, Errors : Boolean;
   end record;
   None : constant Ready := (others => False);
   --  Poll the parent's input writer and output readers. Reclaimed ends
   --  are ignored. Hangup and pipe errors also signal readiness.
   procedure Wait
     (Send, Receive, Errors : Pipe_End;
      Timeout_MS            : Natural;
      Events                : out Ready;
      Result                : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       (Reclaimed (Send) or else Side (Send) = Writing)
       and then (Reclaimed (Receive) or else Side (Receive) = Reading)
       and then (Reclaimed (Errors) or else Side (Errors) = Reading),
     Post   =>
       Result in Ok | Timed_Out | Would_Block | IO_Error
       and then (Result = Ok) = (Events /= None)
       and then (if Events.Send then not Reclaimed (Send))
       and then (if Events.Receive then not Reclaimed (Receive))
       and then (if Events.Errors then not Reclaimed (Errors));
end Host_IO.Polling;
