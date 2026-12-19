with Auth_Inputs; use Auth_Inputs;

package Auth_Sessions
  with SPARK_Mode
is
   subtype Slot is Positive range 1 .. 64;
   subtype Index is Natural range 0 .. Slot'Last;
   function Owner (I : Slot) return User_Id
   is ((I - 1) / 4 + 1);

   type Session is record
      Used         : Boolean := False;
      Key          : Digest := (others => ' ');
      Issued, Seen : Tick := 0;
   end record;
   type Store is array (Slot) of Session;

   type Session_Policy is record
      Idle_TTL : Tick range 1 .. 604_800 := 1_800;
      Abs_TTL  : Tick range 1 .. 2_592_000 := 28_800;
   end record
   with Dynamic_Predicate => Session_Policy.Idle_TTL <= Session_Policy.Abs_TTL;
   Strict : constant Session_Policy := (others => <>);

   function Live
     (S : Session; Now : Tick; Policy : Session_Policy := Strict)
      return Boolean
   is (S.Used
       and then S.Issued <= S.Seen
       and then S.Seen <= Now
       and then Now - S.Seen < Policy.Idle_TTL
       and then Now - S.Issued < Policy.Abs_TTL);

   function Unique (T : Store) return Boolean
   is (for all I in Slot =>
         (for all J in Slot =>
            (if I /= J and T (I).Used and T (J).Used
             then T (I).Key /= T (J).Key)))
   with Ghost;

   function Find (T : Store; Key : Digest) return Index
   with
     Post =>
       (if Find'Result = 0
        then (for all I in Slot => not T (I).Used or T (I).Key /= Key)
        else T (Find'Result).Used and T (Find'Result).Key = Key);

   procedure Revoke (T : in out Store; Key : Digest)
   with
     Pre  => Unique (T),
     Post =>
       Unique (T)
       and (for all I in Slot =>
              (if T'Old (I).Used and T'Old (I).Key = Key
               then not T (I).Used
               else T (I) = T'Old (I)));

   procedure Touch
     (T      : in out Store;
      I      : Slot;
      Now    : Tick;
      Policy : Session_Policy := Strict)
   with
     Pre  => Unique (T) and Live (T (I), Now, Policy),
     Post =>
       Unique (T)
       and T = (T'Old with delta I => (T'Old (I) with delta Seen => Now));

   procedure Install
     (T      : in out Store;
      User   : User_Id;
      Key    : Digest;
      Now    : Tick;
      Added  : out Index;
      Policy : Session_Policy := Strict)
   with
     Pre  => Unique (T),
     Post =>
       Unique (T)
       and (if Added = 0
            then
              T = T'Old
              and ((for some J in Slot => T (J).Used and T (J).Key = Key)
                   or (for all I in Slot =>
                         Owner (I) /= User or Live (T (I), Now, Policy)))
            else
              Owner (Added) = User
              and Live (T (Added), Now, Policy)
              and not Live (T'Old (Added), Now, Policy)
              and T = (T'Old with delta Added => (True, Key, Now, Now)));
end Auth_Sessions;
