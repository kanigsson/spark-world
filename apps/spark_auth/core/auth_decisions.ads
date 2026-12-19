with Auth_Inputs;   use Auth_Inputs;
with Auth_Sessions; use Auth_Sessions;

package Auth_Decisions
  with SPARK_Mode
is
   type Status is (Forbidden, Unauthenticated, Redirect, Allow);
   function Code (Result : Status) return Positive
   is (case Result is
         when Allow           => 204,
         when Forbidden       => 403,
         when Unauthenticated => 401,
         when Redirect        => 303)
   with Post => (Code'Result = 204) = (Result = Allow);
   type Decision is record
      Result : Status;
      User   : Account;
   end record;

   function Eligible
     (T           : Store;
      B           : Browser;
      Token_State : Presence;
      Key         : Digest;
      Count       : Account;
      Now         : Tick;
      I           : Slot;
      Policy      : Session_Policy := Strict) return Boolean
   is (B.Context = Accepted
       and Token_State = Present
       and Owner (I) <= Count
       and Live (T (I), Now, Policy)
       and T (I).Key = Key)
   with Ghost;

   procedure Verify
     (T           : in out Store;
      B           : Browser;
      Token_State : Presence;
      Key         : Digest;
      Count       : Account;
      Now         : Tick;
      D           : out Decision;
      Policy      : Session_Policy := Strict)
   with
     Pre  => Unique (T),
     Post =>
       Unique (T)
       and ((D.Result = Forbidden)
            = (B.Context /= Accepted or Token_State = Invalid))
       and ((D.Result = Allow)
            = (for some I in Slot =>
                 Eligible (T'Old, B, Token_State, Key, Count, Now, I, Policy)))
       and (if D.Result = Allow
            then
              (for all I in Slot =>
                 (if Eligible
                       (T'Old, B, Token_State, Key, Count, Now, I, Policy)
                  then
                    D.User = Owner (I)
                    and T (I) = (T'Old (I) with delta Seen => Now)
                  else T (I) = T'Old (I)))
              and D.User in User_Id
            else T = T'Old and D.User = 0)
       and (if D.Result = Redirect then B.Navigation);
end Auth_Decisions;
