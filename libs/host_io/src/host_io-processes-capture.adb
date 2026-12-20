with Host_IO.Pipes;
with Host_IO.Polling;
with Fast_Strings.Buffers; use Fast_Strings.Buffers;

package body Host_IO.Processes.Capture
  with SPARK_Mode
is
   --  Preserve the first failure while still closing every resource.
   procedure Drop (End_Point : in out Pipe_End; Result : in out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   =>
       Reclaimed (End_Point)
       and then (if Result'Old /= Ok then Result = Result'Old)
   is
      R : Status;
   begin
      if not Reclaimed (End_Point) then
         Pipes.Close (End_Point, R);
         if Result = Ok then
            Result := R;
         end if;
      end if;
   end Drop;

   procedure Keep
     (Block     : String;
      Data      : in out String;
      Last      : in out Natural;
      Truncated : in out Boolean)
   with
     Global => null,
     Always_Terminates,
     Pre    => Last <= Data'Length,
     Post   =>
       (Static =>
          Last = Last'Old + Natural'Min (Block'Length, Data'Length - Last'Old)
          and then Truncated
                   = (Truncated'Old
                      or else Block'Length > Data'Length - Last'Old)
          and then Slice (Data, Last'Old, Last - Last'Old)
                   = Slice (Block, 0, Last - Last'Old)
          and then (for all K in Data'Range =>
                      (if K - Data'First < Last'Old
                         or else K - Data'First >= Last
                       then Data (K) = Data'Old (K))))
   is
      N : constant Natural := Natural'Min (Block'Length, Data'Length - Last);
   begin
      Put (Data, Last, Slice (Block, 0, N));
      Last := Last + N;
      Truncated := Truncated or else N < Block'Length;
   end Keep;

   procedure Drain
     (Pipe      : in out Pipe_End;
      Data      : in out String;
      Last      : in out Natural;
      Truncated : in out Boolean;
      Result    : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       not Reclaimed (Pipe)
       and then Side (Pipe) = Reading
       and then Last <= Data'Length
       and then (if Truncated then Last = Data'Length),
     Post   =>
       (Static =>
          (Reclaimed (Pipe) or else Side (Pipe) = Reading)
          and then Last in Last'Old .. Data'Length
          and then (if Truncated then Last = Data'Length)
          and then (if Truncated'Old then Truncated)
          and then (for all K in Data'Range =>
                      (if K - Data'First < Last'Old
                         or else K - Data'First >= Last
                       then Data (K) = Data'Old (K))))
   is
      Block : String (1 .. 16_384) := [others => ASCII.NUL];
      N     : Natural;
   begin
      Pipes.Read (Pipe, Block, N, Result);
      case Result is
         when Ok           =>
            Keep (Block (1 .. N), Data, Last, Truncated);

         when End_Of_Input =>
            Pipes.Close (Pipe, Result);

         when Would_Block  =>
            Result := Ok;

         when others       =>
            null;
      end case;
   end Drain;

   procedure Feed
     (Pipe   : in out Pipe_End;
      Data   : String;
      Sent   : in out Natural;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       not Reclaimed (Pipe)
       and then Side (Pipe) = Writing
       and then Sent < Data'Length,
     Post   =>
       Sent in Sent'Old .. Data'Length
       and then (Reclaimed (Pipe)
                 or else (Side (Pipe) = Writing and then Sent < Data'Length))
   is
      N : Natural;
   begin
      Pipes.Write
        (Pipe,
         Slice (Data, Sent, Natural'Min (16_384, Data'Length - Sent)),
         N,
         Result);
      Sent := Sent + N;
      if Result = Broken_Pipe or else Sent = Data'Length then
         --  Continue collecting output if the child closed stdin early.
         Pipes.Close (Pipe, Result);
      elsif Result = Would_Block then
         Result := Ok;
      end if;
   end Feed;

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
   is
      P                              : Child;
      Send, Receive, Diagnostics     : Pipe_End;
      Child_In, Child_Out, Child_Err : Pipe_End;
      Now, Until_Time                : Polling.Instant;
      Delay_MS                       : Natural;
      Events                         : Polling.Ready;
      R, Signal_Status               : Status;
   begin
      Summary := (others => <>);
      Clocks.Monotonic (Now, R);
      Until_Time := Polling.Deadline (Now, Timeout_MS);
      if R = Ok then
         Pipes.Open (Child_In, Send, R, Nonblocking_Write => True);
      end if;
      if R = Ok then
         Pipes.Open (Receive, Child_Out, R, Nonblocking_Read => True);
      end if;
      if R = Ok and then not Inherit_Errors then
         Pipes.Open (Diagnostics, Child_Err, R, Nonblocking_Read => True);
      end if;
      if R = Ok then
         Spawn
           (P,
            Program,
            Args,
            Child_In,
            Child_Out,
            Child_Err,
            R,
            Directory,
            Environment,
            New_Group => True);
      end if;
      Drop (Child_In, R);
      Drop (Child_Out, R);
      Drop (Child_Err, R);
      pragma
        Assert
          (Reclaimed (Child_In)
             and then Reclaimed (Child_Out)
             and then Reclaimed (Child_Err));
      if Input'Length = 0 then
         Drop (Send, R);
      end if;

      while R = Ok loop
         pragma Loop_Invariant (not Reclaimed (P));
         pragma
           Loop_Invariant
             (Reclaimed (Send)
                or else (Side (Send) = Writing
                         and then Summary.Sent < Input'Length));
         pragma
           Loop_Invariant
             (Reclaimed (Receive) or else Side (Receive) = Reading);
         pragma
           Loop_Invariant
             (Reclaimed (Diagnostics) or else Side (Diagnostics) = Reading);
         pragma
           Loop_Invariant
             (Summary.Sent <= Input'Length
                and then Summary.Received <= Output'Length
                and then Summary.Diagnostics <= Errors'Length);
         pragma
           Loop_Invariant
             (if Summary.Output_Truncated
                then Summary.Received = Output'Length);
         pragma
           Loop_Invariant
             (if Summary.Errors_Truncated
                then Summary.Diagnostics = Errors'Length);
         pragma
           Loop_Invariant
             (if Inherit_Errors
                then
                  Reclaimed (Diagnostics)
                  and then Summary.Diagnostics = 0
                  and then not Summary.Errors_Truncated);

         pragma
           Loop_Invariant
             (Static =>
                (for all K in Output'Range =>
                   (if K - Output'First >= Summary.Received
                    then Output (K) = Output'Loop_Entry (K))));
         pragma
           Loop_Invariant
             (Static =>
                (for all K in Errors'Range =>
                   (if K - Errors'First >= Summary.Diagnostics
                    then Errors (K) = Errors'Loop_Entry (K))));

         --  Keep the group leader waitable until every pipe is closed.
         --  A descendant may still be holding the output descriptors.
         declare
            Finished_IO : constant Boolean :=
              Reclaimed (Send)
              and then Reclaimed (Receive)
              and then Reclaimed (Diagnostics);
         begin
            if Finished_IO then
               Wait (P, Summary.Finish, Blocking => False);
               exit when Summary.Finish.State /= Running;
            end if;
            Clocks.Monotonic (Now, R);
            exit when R /= Ok;
            Delay_MS := Polling.Remaining (Now, Until_Time);
            if Delay_MS = 0 then
               R := Timed_Out;
               exit;
            end if;
            Polling.Wait
              (Send,
               Receive,
               Diagnostics,
               (if Finished_IO then Natural'Min (Delay_MS, 5) else Delay_MS),
               Events,
               R);
         end;
         if R in Timed_Out | Would_Block then
            R := Ok;
         elsif R = Ok then
            if Events.Send then
               Feed (Send, Input, Summary.Sent, R);
            end if;
            if R = Ok and then Events.Receive then
               Drain
                 (Receive,
                  Output,
                  Summary.Received,
                  Summary.Output_Truncated,
                  R);
            end if;
            if R = Ok and then Events.Errors then
               Drain
                 (Diagnostics,
                  Errors,
                  Summary.Diagnostics,
                  Summary.Errors_Truncated,
                  R);
            end if;
            if R = Ok
              and then Stop_On_Overflow
              and then (Summary.Output_Truncated
                        or else Summary.Errors_Truncated)
            then
               R := Limit_Exceeded;
            end if;
         end if;
      end loop;

      Drop (Send, R);
      Drop (Receive, R);
      Drop (Diagnostics, R);
      pragma
        Assert
          (Reclaimed (Send)
             and then Reclaimed (Receive)
             and then Reclaimed (Diagnostics));
      if not Reclaimed (P) then
         Kill (P, Signal_Status);
         Wait (P, Summary.Finish);
         pragma Assert (Reclaimed (P));
         if Signal_Status /= Ok and then Summary.Finish.State = Lost then
            R := Signal_Status;
         end if;
      end if;
      if R = Ok then
         if Summary.Finish.State = Lost then
            R := IO_Error;
         elsif Summary.Output_Truncated or else Summary.Errors_Truncated then
            R := Limit_Exceeded;
         elsif Summary.Sent < Input'Length then
            R := Broken_Pipe;
         end if;
      end if;
      Summary.Result := R;
   end Run;
end Host_IO.Processes.Capture;
