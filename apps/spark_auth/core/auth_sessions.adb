package body Auth_Sessions
  with SPARK_Mode
is
   function Find (T : Store; Key : Digest) return Index is
   begin
      for I in Slot loop
         if T (I).Used and then Same (T (I).Key, Key) then
            return I;
         end if;
         pragma
           Loop_Invariant
             (for all J in Slot'First .. I =>
                not T (J).Used or T (J).Key /= Key);
      end loop;
      return 0;
   end Find;

   procedure Revoke (T : in out Store; Key : Digest) is
      I : constant Index := Find (T, Key);
   begin
      if I /= 0 then
         T (I) := (others => <>);
      end if;
   end Revoke;

   procedure Touch
     (T      : in out Store;
      I      : Slot;
      Now    : Tick;
      Policy : Session_Policy := Strict) is
   begin
      T (I).Seen := Now;
   end Touch;

   procedure Install
     (T      : in out Store;
      User   : User_Id;
      Key    : Digest;
      Now    : Tick;
      Added  : out Index;
      Policy : Session_Policy := Strict) is
   begin
      Added := 0;
      if Find (T, Key) /= 0 then
         return;
      end if;
      for I in Slot loop
         if Owner (I) = User and then not Live (T (I), Now, Policy) then
            T (I) := (True, Key, Now, Now);
            Added := I;
            return;
         end if;
         pragma
           Loop_Invariant
             (for all J in Slot'First .. I =>
                Owner (J) /= User or Live (T (J), Now, Policy));
      end loop;
   end Install;
end Auth_Sessions;
