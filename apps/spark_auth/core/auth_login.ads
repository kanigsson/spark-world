with Auth_Paths;    use Auth_Paths;
with Auth_Inputs;   use Auth_Inputs;
with Auth_Sessions; use Auth_Sessions;
with Auth_Limits;   use Auth_Limits;

package Auth_Login
  with SPARK_Mode
is
   type Purpose is (Login, Logout);
   type Challenge is record
      Pending : Boolean := False;
      Action  : Purpose := Login;
      Key     : Digest := (others => ' ');
      Created : Tick := 0;
      Target  : Destination := Root;
   end record;
   subtype Position is Positive range 1 .. 256;
   type Challenges is array (Position) of Challenge;
   type Forms is record
      Items  : Challenges;
      Cursor : Position := 1;
   end record;
   procedure Offer
     (F      : in out Forms;
      Action : Purpose;
      Key    : Digest;
      Now    : Tick;
      Target : Destination := Root)
   with
     Post =>
       F.Items
       = (F'Old.Items
          with delta F'Old.Cursor => (True, Action, Key, Now, Target))
       and F.Cursor
           = (if F'Old.Cursor = Position'Last then 1 else F'Old.Cursor + 1);

   function Matches
     (C : Challenge; Action : Purpose; Key : Digest; Now : Tick) return Boolean
   is (C.Pending
       and then C.Action = Action
       and then Same (C.Key, Key)
       and then C.Created <= Now
       and then Now - C.Created < 300);

   procedure Consume
     (F      : in out Forms;
      Action : Purpose;
      Key    : Digest;
      Now    : Tick;
      OK     : out Boolean;
      Target : out Destination)
   with
     Post =>
       OK
       = (for some I in Position =>
            Matches (F'Old.Items (I), Action, Key, Now))
       and (for all I in Position =>
              (if Matches (F'Old.Items (I), Action, Key, Now)
               then not F.Items (I).Pending
               else F.Items (I) = F'Old.Items (I)))
       and F.Cursor = F'Old.Cursor
       and (if OK
            then
              (for some I in Position =>
                 Matches (F'Old.Items (I), Action, Key, Now)
                 and Target = F'Old.Items (I).Target)
            else Target = Root);

   procedure Bind_Login
     (Requests, Pending     : in out Forms;
      Request_Key, Form_Key : Digest;
      Now                   : Tick)
   with
     Post =>
       (for all I in Position =>
          not Matches (Requests.Items (I), Login, Request_Key, Now))
       and (for all I in Position =>
              (if not Matches (Requests'Old.Items (I), Login, Request_Key, Now)
               then Requests.Items (I) = Requests'Old.Items (I)))
       and Pending.Items (Pending'Old.Cursor).Pending
       and Pending.Items (Pending'Old.Cursor).Action = Login
       and Pending.Items (Pending'Old.Cursor).Key = Form_Key
       and Pending.Items (Pending'Old.Cursor).Created = Now
       and (if (for some I in Position =>
                  Matches (Requests'Old.Items (I), Login, Request_Key, Now))
            then
              (for some I in Position =>
                 Matches (Requests'Old.Items (I), Login, Request_Key, Now)
                 and Pending.Items (Pending'Old.Cursor).Target
                     = Requests'Old.Items (I).Target)
            else Pending.Items (Pending'Old.Cursor).Target = Root)
       and (for all I in Position =>
              (if I /= Pending'Old.Cursor
               then Pending.Items (I) = Pending'Old.Items (I)));

   type Attempt is record
      Id, Started : Tick := 0;
      User        : Account := 0;
      Form        : Digest := (others => ' ');
      Target      : Destination := Root;
   end record;
   type Worker is record
      Busy : Boolean := False;
      Job  : Attempt;
   end record;

   procedure Start
     (W       : in out Worker;
      C       : in out Counters;
      User    : Account;
      Peer    : Source;
      Form    : Digest;
      Now     : Tick;
      Started : out Boolean;
      Target  : Destination := Root)
   with
     Post =>
       Started
       = (not W'Old.Busy
          and W'Old.Job.Id < Tick'Last
          and Eligible (C'Old, User, Peer, Now))
       and then (if Started
                 then
                   W.Busy
                   and W.Job = (W'Old.Job.Id + 1, Now, User, Form, Target)
                 else W = W'Old and C = C'Old);

   type Admission is (Expired, Signed_Out, Throttled, Check_Password);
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
   with
     Pre  => Unique (T),
     Post =>
       Unique (T)
       and ((Status = Expired)
            = (for all I in Position =>
                 not Matches (F'Old.Items (I), Action, Form, Now)))
       and (for all I in Position =>
              not Matches (F.Items (I), Action, Form, Now))
       and ((Status = Signed_Out) = (Action = Logout and Status /= Expired))
       and (if Status = Signed_Out and Replace
            then
              (for all I in Slot =>
                 (if T'Old (I).Key = Previous
                  then not T (I).Used
                  else T (I) = T'Old (I)))
            else T = T'Old)
       and ((Status = Check_Password)
            = (Status /= Expired
               and Action = Login
               and not W'Old.Busy
               and W'Old.Job.Id < Tick'Last
               and Eligible (C'Old, User, Peer, Now)))
       and (if Status = Check_Password
            then
              W.Busy
              and W.Job = Job
              and Job.User = User
              and Job.Form = Form
              and (for some I in Position =>
                     Matches (F'Old.Items (I), Login, Form, Now)
                     and Job.Target = F'Old.Items (I).Target)
              and Job.Started = Now
              and Job.Id > W'Old.Job.Id
            else W = W'Old and C = C'Old);

   function Authenticated
     (W : Worker; Job : Attempt; Success : Boolean; Now : Tick) return Boolean
   is (W.Busy
       and then W.Job = Job
       and then Success
       and then Job.User /= 0
       and then Job.Started <= Now
       and then Now - Job.Started < 8);

   type Outcome is (Rejected, Full, Issued);
   procedure Finish
     (W                : in out Worker;
      T                : in out Store;
      Job              : Attempt;
      Success, Replace : Boolean;
      Previous, Fresh  : Digest;
      Now              : Tick;
      Result           : out Outcome;
      Policy           : Session_Policy := Strict)
   with
     Pre  => Unique (T),
     Post =>
       Unique (T)
       and W.Job = W'Old.Job
       and W.Busy = (W'Old.Busy and W'Old.Job /= Job)
       and (if not Authenticated (W'Old, Job, Success, Now)
            then Result = Rejected)
       and (if Result = Issued
            then
              (for some I in Slot =>
                 Owner (I) = Job.User
                 and T (I) = (True, Fresh, Now, Now)
                 and Live (T (I), Now, Policy)
                 and (not Live (T'Old (I), Now, Policy)
                      or (Replace and T'Old (I).Key = Previous)))
              and (for all I in Slot =>
                     (if (Owner (I) /= Job.User
                          or Live (T'Old (I), Now, Policy))
                        and (not Replace or T'Old (I).Key /= Previous)
                      then T (I) = T'Old (I)))
              and (if Replace
                   then
                     (for all I in Slot =>
                        not T (I).Used or T (I).Key /= Previous))
            else T = T'Old);
end Auth_Login;
