with Interfaces; use Interfaces;
with Native;     use Native;

package Policy
  with SPARK_Mode
is
   --  A zero budget asks the OS to check for an already finished child
   --  before attributing its death to the wall deadline.
   function Wait_Ms (Limit, Used : Unsigned_64; Cap : Positive) return Natural
   is (if Limit = 0
       then Cap
       elsif Used >= Limit
       then 0
       elsif Limit - Used >= Unsigned_64 (Cap)
       then Cap
       else Natural (Limit - Used))
   with
     Post =>
       Wait_Ms'Result <= Cap
       and (Wait_Ms'Result = 0) = (Limit /= 0 and Used >= Limit)
       and (if Limit > Used then Unsigned_64 (Wait_Ms'Result) <= Limit - Used);

   function Exit_Code (Result : Answer) return Natural
   is (case Result.Cause is
         when Exited                      => Natural (Result.Code mod 256),
         when Signaled                    =>
           128 + Natural (Result.Code mod 128),
         when CPU_Limit | Wall_Limit      => 124,
         when Runner_Error                => 125,
         when Cancelled_Run | Parent_Lost => 130)
   with Post => Exit_Code'Result <= 255;

   function Cancellation (State : Client_State) return Reason
   is (if State = Lost then Parent_Lost else Cancelled_Run)
   with Pre => State /= Alive;

   function At_Limit (CPU : Long_Float; Limit : Unsigned_32) return Boolean
   is (Limit /= 0 and then CPU >= Long_Float (Limit));

   --  Observe the process before considering cancellation or wall expiry.
   function Poll_Complete
     (Seen : Observation; Limit : Unsigned_32) return Boolean
   is (Seen.Kind /= Pending or else At_Limit (Seen.Sample, Limit));

   --  Preserve the observed code and final CPU time. Only a wall or
   --  client decision can take precedence over a failed reap.
   function Classify
     (Seen         : Observation;
      Final        : Cleanup;
      Limit        : Unsigned_32;
      Client       : Client_State;
      Wall_Expired : Boolean) return Answer
   with
     Global => null,
     Pre    => Poll_Complete (Seen, Limit) or Client /= Alive or Wall_Expired,
     Post   =>
       Classify'Result.CPU = Final.CPU
       and (if not Poll_Complete (Seen, Limit)
            then
              Classify'Result.Cause
              = (if Client = Alive then Wall_Limit else Cancellation (Client))
            elsif Final.State /= Collected or Seen.Kind = Poll_Error
            then Classify'Result.Cause = Runner_Error
            elsif Seen.Kind in Exit_Status | Quota_Status
            then Classify'Result.Cause in Exited | CPU_Limit
            elsif Seen.Kind in Signal_Status | XCPU_Status
            then Classify'Result.Cause in Signaled | CPU_Limit
            else Classify'Result.Cause = CPU_Limit)
       and (Classify'Result.Cause = CPU_Limit)
           = (Final.State = Collected
              and Limit /= 0
              and (Seen.Kind = XCPU_Status
                   or (Seen.Kind = Pending
                       and Seen.Sample >= Long_Float (Limit))
                   or (Seen.Kind = Quota_Status
                       and Final.CPU >= Long_Float (Limit))))
       and Classify'Result.Code
           = (if Classify'Result.Cause in Exited | Signaled | CPU_Limit
                and Seen.Kind /= Pending
              then Seen.Code
              else 0);
end Policy;
