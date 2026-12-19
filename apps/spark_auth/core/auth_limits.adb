package body Auth_Limits
  with SPARK_Mode
is
   procedure Charge
     (C        : in out Counters;
      User     : Account;
      Peer     : Source;
      Now      : Tick;
      Accepted : out Boolean) is
   begin
      Accepted := Eligible (C, User, Peer, Now);
      if Accepted then
         C.Global := Next (C.Global, Now);
         C.Users (User) := Next (C.Users (User), Now);
         C.Peers (Peer) := Next (C.Peers (Peer), Now);
      end if;
   end Charge;
end Auth_Limits;
