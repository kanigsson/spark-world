with Ada.Text_IO;
with Interfaces; use Interfaces;
with Native;     use Native;
with Policy;     use Policy;

procedure Test_Policy is
   --  Exercise both platforms' observations without relying on OS timing.
   procedure Check
     (Seen     : Observation;
      Expected : Reason;
      Code     : Unsigned_32 := 0;
      State    : Reap_State := Collected;
      CPU      : Long_Float := 0.5;
      Limit    : Unsigned_32 := 1;
      Client   : Client_State := Alive;
      Wall     : Boolean := False)
   is
      Result : constant Answer :=
        Classify (Seen, (State, CPU), Limit, Client, Wall);
   begin
      pragma Assert (Result = (Expected, Code, CPU));
   end Check;

   Running  : constant Observation := (Pending, 0, 0.0);
   Returned : constant Observation := (Exit_Status, 125, 0.0);
   Quota    : constant Observation := (Quota_Status, 1816, 0.0);
   Sampled  : constant Observation := (Pending, 0, 1.0);
   XCPU     : constant Observation := (XCPU_Status, 24, 0.0);
begin
   pragma Assert (Poll_Complete (Returned, 1));
   Check (Returned, Exited, 125, Client => Cancelled, Wall => True);
   Check (Returned, Runner_Error, State => Launch_Failed);
   Check (Returned, Runner_Error, State => Reap_Failed);
   Check ((Poll_Error, 0, 0.0), Runner_Error, Wall => True);

   --  Cleanup errors cannot change an earlier wall or client decision.
   Check (Running, Wall_Limit, State => Reap_Failed, Wall => True);
   Check
     (Running,
      Cancelled_Run,
      State  => Reap_Failed,
      Client => Cancelled,
      Wall   => True);
   Check (Running, Parent_Lost, State => Reap_Failed, Client => Lost);

   --  Only a live sample can trigger an early stop. CPU measured later
   --  cannot turn a wall timeout into a sampled timeout.
   pragma Assert (not Poll_Complete ((Pending, 0, 0.99), 1));
   pragma Assert (not Poll_Complete (Sampled, 0));
   pragma Assert (Poll_Complete (Sampled, 1));
   Check (Running, Wall_Limit, CPU => 1.0, Wall => True);
   Check (Sampled, CPU_Limit, CPU => 1.0, Wall => True);
   Check (Sampled, Runner_Error, State => Reap_Failed);

   Check
     ((Exit_Status, Unsigned_32'Last, 0.0),
      Exited,
      Unsigned_32'Last,
      CPU => 2.0);
   Check ((Signal_Status, 15, 0.0), Signaled, 15, CPU => 2.0);
   Check (Quota, Exited, 1816);
   Check (Quota, Exited, 1816, CPU => 1.0, Limit => 0);
   Check (Quota, CPU_Limit, 1816, CPU => 1.0);
   Check (Quota, Runner_Error, State => Reap_Failed, CPU => 1.0);
   Check (XCPU, Signaled, 24, Limit => 0);
   Check (XCPU, CPU_Limit, 24);
   Ada.Text_IO.Put_Line ("PASS: slotrun result classification");
end Test_Policy;
