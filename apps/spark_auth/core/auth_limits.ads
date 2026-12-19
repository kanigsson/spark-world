with Auth_Inputs; use Auth_Inputs;

package Auth_Limits
  with SPARK_Mode
is
   subtype Source is Natural range 0 .. 255;
   subtype Quota is Positive range 1 .. 30;
   type Window is record
      Start : Tick := 0;
      Used  : Natural range 0 .. Quota'Last := 0;
   end record;
   type Account_Limits is array (Account) of Window;
   type Peer_Limits is array (Source) of Window;
   type Counters is record
      Global : Window;
      Users  : Account_Limits;
      Peers  : Peer_Limits;
   end record;

   function Current (W : Window; Now : Tick) return Window
   is (if Now >= W.Start and then Now - W.Start >= 60 then (Now, 0) else W);

   function Available (W : Window; Limit : Quota; Now : Tick) return Boolean
   is (Now >= W.Start and Current (W, Now).Used < Limit);

   function Next (W : Window; Now : Tick) return Window
   is (Current (W, Now).Start, Current (W, Now).Used + 1)
   with Pre => Current (W, Now).Used < Quota'Last;

   function Eligible
     (C : Counters; User : Account; Peer : Source; Now : Tick) return Boolean
   is (Available (C.Global, 30, Now)
       and Available (C.Users (User), 6, Now)
       and Available (C.Peers (Peer), 12, Now));

   procedure Charge
     (C        : in out Counters;
      User     : Account;
      Peer     : Source;
      Now      : Tick;
      Accepted : out Boolean)
   with
     Post =>
       Accepted = Eligible (C'Old, User, Peer, Now)
       and then (if Accepted
                 then
                   C.Global = Next (C'Old.Global, Now)
                   and C.Users
                       = (C'Old.Users
                          with delta User => Next (C'Old.Users (User), Now))
                   and C.Peers
                       = (C'Old.Peers
                          with delta Peer => Next (C'Old.Peers (Peer), Now))
                 else C = C'Old);
end Auth_Limits;
