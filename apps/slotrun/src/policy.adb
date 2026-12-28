package body Policy
  with SPARK_Mode
is
   function Classify
     (Seen         : Observation;
      Final        : Cleanup;
      Limit        : Unsigned_32;
      Client       : Client_State;
      Wall_Expired : Boolean) return Answer is
   begin
      --  Wall and client decisions survive cleanup errors.
      if not Poll_Complete (Seen, Limit) then
         return
           ((if Client = Alive then Wall_Limit else Cancellation (Client)),
            0,
            Final.CPU);
      elsif Final.State /= Collected then
         return (Runner_Error, 0, Final.CPU);
      end if;

      case Seen.Kind is
         when Poll_Error                  =>
            return (Runner_Error, 0, Final.CPU);

         when Pending                     =>
            --  A Windows CPU sample triggered the stop.
            return (CPU_Limit, 0, Final.CPU);

         when Exit_Status | Quota_Status  =>
            --  Applications can also return Windows quota codes voluntarily.
            return
              ((if Seen.Kind = Quota_Status
                  and then At_Limit (Final.CPU, Limit)
                then CPU_Limit
                else Exited),
               Seen.Code,
               Final.CPU);

         when Signal_Status | XCPU_Status =>
            return
              ((if Seen.Kind = XCPU_Status and Limit /= 0
                then CPU_Limit
                else Signaled),
               Seen.Code,
               Final.CPU);
      end case;
   end Classify;
end Policy;
