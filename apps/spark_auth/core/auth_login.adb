package body Auth_Login
  with SPARK_Mode
is
   procedure Offer
     (F      : in out Forms;
      Action : Purpose;
      Key    : Digest;
      Now    : Tick;
      Target : Destination := Root) is
   begin
      F.Items (F.Cursor) := (True, Action, Key, Now, Target);
      F.Cursor := (if F.Cursor = Position'Last then 1 else F.Cursor + 1);
   end Offer;

   procedure Consume
     (F      : in out Forms;
      Action : Purpose;
      Key    : Digest;
      Now    : Tick;
      OK     : out Boolean;
      Target : out Destination) is
   begin
      OK := False;
      Target := Root;
      for I in Position loop
         if Matches (F.Items (I), Action, Key, Now) then
            OK := True;
            Target := F.Items (I).Target;
            F.Items (I).Pending := False;
         end if;
         pragma
           Loop_Invariant
             (if OK
                then
                  (for some J in 1 .. I =>
                     Matches (F.Items'Loop_Entry (J), Action, Key, Now)
                     and Target = F.Items'Loop_Entry (J).Target)
                else Target = Root);
         pragma
           Loop_Invariant
             (OK
                = (for some J in 1 .. I =>
                     Matches (F.Items'Loop_Entry (J), Action, Key, Now)));
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                (if Matches (F.Items'Loop_Entry (J), Action, Key, Now)
                 then not F.Items (J).Pending
                 else F.Items (J) = F.Items'Loop_Entry (J)));
      end loop;
   end Consume;

   procedure Bind_Login
     (Requests, Pending     : in out Forms;
      Request_Key, Form_Key : Digest;
      Now                   : Tick)
   is
      Found  : Boolean;
      Target : Destination;
   begin
      Consume (Requests, Login, Request_Key, Now, Found, Target);
      Offer (Pending, Login, Form_Key, Now, (if Found then Target else Root));
   end Bind_Login;

   procedure Start
     (W       : in out Worker;
      C       : in out Counters;
      User    : Account;
      Peer    : Source;
      Form    : Digest;
      Now     : Tick;
      Started : out Boolean;
      Target  : Destination := Root) is
   begin
      Started := False;
      if not W.Busy and W.Job.Id < Tick'Last then
         Charge (C, User, Peer, Now, Started);
         if Started then
            W := (True, (W.Job.Id + 1, Now, User, Form, Target));
         end if;
      end if;
   end Start;

   procedure Submit
     (W              : in out Worker;
      C              : in out Counters;
      F              : in out Forms;
      T              : in out Store;
      Action         : Purpose;
      Form, Previous : Digest;
      Replace        : Boolean;
      User           : Account;
      Peer           : Source;
      Now            : Tick;
      Job            : out Attempt;
      Status         : out Admission)
   is
      OK     : Boolean;
      Target : Destination;
   begin
      Job := (others => <>);
      Consume (F, Action, Form, Now, OK, Target);
      if not OK then
         Status := Expired;
      elsif Action = Logout then
         if Replace then
            Revoke (T, Previous);
         end if;
         Status := Signed_Out;
      else
         Start (W, C, User, Peer, Form, Now, OK, Target);
         if OK then
            Status := Check_Password;
            Job := W.Job;
         else
            Status := Throttled;
         end if;
      end if;
   end Submit;

   procedure Finish
     (W                : in out Worker;
      T                : in out Store;
      Job              : Attempt;
      Success, Replace : Boolean;
      Previous, Fresh  : Digest;
      Now              : Tick;
      Result           : out Outcome;
      Policy           : Session_Policy := Strict)
   is
      Candidate : Store := T;
      Added     : Index;
      Valid     : constant Boolean := Authenticated (W, Job, Success, Now);
   begin
      Result := Rejected;
      if W.Job = Job then
         W.Busy := False;
      end if;
      if not Valid or else (Replace and then Same (Previous, Fresh)) then
         return;
      end if;
      if Replace then
         Revoke (Candidate, Previous);
      end if;
      Install (Candidate, Job.User, Fresh, Now, Added, Policy);
      if Added = 0 then
         Result := Full;
      else
         T := Candidate;
         Result := Issued;
      end if;
   end Finish;
end Auth_Login;
