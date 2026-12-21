with Host_IO.Poll_Core; use Host_IO.Poll_Core;

package body Host_IO.Polling
  with SPARK_Mode
is
   procedure Watch (Stream : Standard_Stream; Item : out Poll_Request) is
   begin
      Item.FD := Standard_Stream'Pos (Stream);
      Item.Way := (if Stream = Standard_Input then Reading else Writing);
   end Watch;
   procedure Watch (Pipe : Pipe_End; Item : out Poll_Request) is
   begin
      Item.FD := Number (Pipe);
      Item.Way := Side (Pipe);
   end Watch;

   procedure Wait
     (Choose     :
        not null access procedure (Index : Slot; Item : out Poll_Request);
      Timeout_MS : Natural;
      Events     : out Flags;
      Result     : out Status)
   is
      FDs, Writes, Active : Numbers (Events'Range);
   begin
      for I in Events'Range loop
         declare
            Item : Poll_Request;
         begin
            Choose (I, Item);
            FDs (I) := Item.FD;
            Writes (I) := Direction'Pos (Item.Way);
         end;
      end loop;
      Poll (FDs, Writes, Timeout_MS, Active, Result);
      Events := [others => False];
      for I in Events'Range loop
         Events (I) := Active (I) /= 0;
         pragma
           Loop_Invariant
             (for all K in Events'First .. I =>
                Events (K) = (Active (K) /= 0));
      end loop;
   end Wait;

   procedure Wait
     (Send, Receive, Errors : Pipe_End;
      Timeout_MS            : Natural;
      Events                : out Ready;
      Result                : out Status)
   is
      Active : Numbers (1 .. 3);
   begin
      Poll
        ([Number (Send), Number (Receive), Number (Errors)],
         [1, 0, 0],
         Timeout_MS,
         Active,
         Result);
      Events :=
        (Active (1) /= 0 and then not Reclaimed (Send),
         Active (2) /= 0 and then not Reclaimed (Receive),
         Active (3) /= 0 and then not Reclaimed (Errors));
      --  Preserve the original three-pipe interruption convention.
      if Result = Interrupted then
         Result := Would_Block;
      elsif Result = Ok and then Events = None then
         Result := Timed_Out;
      end if;
   end Wait;
end Host_IO.Polling;
