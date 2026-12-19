with Login_Tests;
with Ada.Text_IO;
with Auth_Decisions; use Auth_Decisions;
with Auth_Inputs;    use Auth_Inputs;
with Auth_Sessions;  use Auth_Sessions;

procedure Core_Tests is
   Key     : constant Digest := (others => 'a');
   Other   : constant Digest := (others => 'b');
   Allowed : constant Browser := (Accepted, False);
   Times   : constant array (1 .. 7) of Tick :=
     (0, 1, 1799, 1800, 28799, 28800, Tick'Last);
   C       : Credential;

   --  One-record reference model. Exhaust every trace of four operations.
   type Op is (Request, Wrong_Key, Logout, Bad_Host, Wait_Idle);
   procedure Trace (T : Store; Valid : Boolean; Now : Tick; Depth : Natural) is
      Copy : Store;
      D    : Decision;
   begin
      if Depth = 0 then
         return;
      end if;
      for Action in Op loop
         Copy := T;
         case Action is
            when Logout    =>
               Revoke (Copy, Key);
               Trace (Copy, False, Now, Depth - 1);

            when Wait_Idle =>
               Trace (Copy, False, Now + 1800, Depth - 1);

            when others    =>
               Verify
                 (Copy,
                  ((if Action = Bad_Host then Invalid_Context else Accepted),
                   True),
                  Present,
                  (if Action = Wrong_Key then Other else Key),
                  16,
                  Now,
                  D);
               pragma
                 Assert ((D.Result = Allow) = (Valid and Action = Request));
               if D.Result = Allow then
                  pragma Assert (D.User = 16);
               else
                  pragma Assert (T = Copy);
               end if;
               Trace (Copy, Valid, Now, Depth - 1);
         end case;
      end loop;
   end Trace;
   T : Store;
   D : Decision;
begin
   T (64) := (True, Key, 0, 0);
   Trace (T, True, 0, 4);
   for Now of Times loop
      for State in Presence loop
         T (64) := (True, Key, 0, 0);
         Verify (T, Allowed, State, Key, 16, Now, D);
         pragma Assert ((D.Result = Allow) = (State = Present and Now < 1800));
         T (64) := (True, Key, 0, Now);
         Verify (T, Allowed, State, Key, 16, Now, D);
         pragma
           Assert ((D.Result = Allow) = (State = Present and Now < 28800));
      end loop;
   end loop;
   T (64) := (True, Key, 1, 1);
   Verify (T, Allowed, Present, Key, 16, 0, D);
   pragma Assert (D.Result /= Allow);
   Verify (T, Allowed, Present, Key, 15, 1, D);
   pragma Assert (D.Result /= Allow);
   Include (C, Token'(others => '1'));
   pragma Assert (C.State = Present);
   Include (C, C.Value);
   pragma Assert (C.State = Invalid);
   pragma Assert (not Is_Token (Token'(others => 'A')));
   pragma Assert (Boundary ("abc;", ';') = 4);
   pragma
     Assert
       (Parse ("__Host-spark=" & C.Value & "; __Host-spark=" & C.Value)
          .Session
          .State
          = Invalid);
   pragma
     Assert (Parse ("foo=1; __Host-spark=" & C.Value).Session.State = Present);
   declare
      Long  : constant Session_Policy := (86_400, 604_800);
      Added : Index;
      Slots : Store;
   begin
      Install (Slots, 1, Key, 0, Added, Long);
      pragma Assert (Added = 1);
      Verify (Slots, Allowed, Present, Key, 1, 86_399, D, Long);
      pragma Assert (D.Result = Allow and Slots (1).Seen = 86_399);
      Install (Slots, 1, Other, 86_400, Added, Long);
      pragma Assert (Added = 2);
      Verify (Slots, Allowed, Present, Key, 1, 172_799, D, Long);
      pragma Assert (D.Result = Unauthenticated);
      Revoke (Slots, Other);
      pragma Assert (Find (Slots, Other) = 0);
      Install (Slots, 1, Other, 172_799, Added, Long);
      pragma Assert (Added = 1);
      Slots (1) := (True, Other, 0, 604_798);
      Verify (Slots, Allowed, Present, Other, 1, 604_799, D, Long);
      pragma Assert (D.Result = Allow);
      Verify (Slots, Allowed, Present, Other, 1, 604_800, D, Long);
      pragma Assert (D.Result = Unauthenticated);
   end;
   Login_Tests;
   Ada.Text_IO.Put_Line ("Core tests passed");
end Core_Tests;
