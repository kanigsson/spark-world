procedure Collect (Host : Platform; Final : out Cleanup) with SPARK_Mode is
   Drain_Phase : constant Process_State :=
     (if Host = Unix then Waited else Stop_Requested);

   procedure Drain (Result : out Drain_Result)
   with
     Always_Terminates => False,
     Pre               => Life = Drain_Phase,
     Post              => Life = Life'Old and Result in Drained | Drain_Failed
   is
   begin
      loop
         pragma Loop_Invariant (Life = Drain_Phase);
         Drain_Step (Result);
         exit when Result in Drained | Drain_Failed;
      end loop;
   end Drain;

   Tree, Direct : Termination;
   Leader       : Leader_Result;
   Descendants  : Drain_Result;
   Release      : Release_Result;
begin
   case Host is
      when Unix    =>
         --  The unreaped PID still identifies the original group. Even
         --  if that group is gone, the leader may have joined another.
         Stop (Unix_Group, Tree);
         Stop (Unix_Leader, Direct);
         Wait_Leader (Leader, Final.CPU);
         if Leader = Leader_Reaped then
            Drain (Descendants);
         else
            Descendants := Drain_Failed;
         end if;

      when Windows =>
         --  The job includes the leader. If termination failed, Stop
         --  closed the job for kill-on-close and we cannot query it.
         Stop (Windows_Job, Tree);
         Direct := Tree;
         if Tree = Stop_Sent then
            Drain (Descendants);
         else
            Descendants := Drain_Failed;
         end if;
         Wait_Leader (Leader, Final.CPU);
   end case;
   Release_Child (Leader, Release);

   if Tree = Stop_Failed
     or Direct = Stop_Failed
     or Leader = Leader_Failed
     or Descendants = Drain_Failed
     or Release = Release_Failed
   then
      Final.State := Reap_Failed;
   elsif Release = Launch_Marker then
      Final.State := Launch_Failed;
   else
      Final.State := Collected;
   end if;

   pragma
     Assert
       ((Final.State = Collected)
          = (Tree /= Stop_Failed
             and Direct /= Stop_Failed
             and Leader = Leader_Reaped
             and Descendants = Drained
             and Release = Released));
end Collect;
