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
end Policy;
