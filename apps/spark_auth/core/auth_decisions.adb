package body Auth_Decisions
  with SPARK_Mode
is
   procedure Verify
     (T           : in out Store;
      B           : Browser;
      Token_State : Presence;
      Key         : Digest;
      Count       : Account;
      Now         : Tick;
      D           : out Decision;
      Policy      : Session_Policy := Strict)
   is
      I : constant Index := Find (T, Key);
      --  Only the matching slot can witness the admission rule.
   begin
      pragma
        Assert
          (for all J in Slot =>
             (if Eligible (T, B, Token_State, Key, Count, Now, J, Policy)
              then J = I));
      if B.Context /= Accepted or Token_State = Invalid then
         D := (Forbidden, 0);
      elsif Token_State = Present
        and then I /= 0
        and then Owner (I) <= Count
        and then Live (T (I), Now, Policy)
      then
         pragma
           Assert (Eligible (T, B, Token_State, Key, Count, Now, I, Policy));
         D := (Allow, Owner (I));
         Touch (T, I, Now, Policy);
      else
         pragma
           Assert
             (for all J in Slot =>
                not Eligible (T, B, Token_State, Key, Count, Now, J, Policy));
         D := ((if B.Navigation then Redirect else Unauthenticated), 0);
      end if;
   end Verify;
end Auth_Decisions;
