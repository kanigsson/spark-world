with Auth_Paths;    use Auth_Paths;
with Auth_Inputs;   use Auth_Inputs;
with Auth_Sessions; use Auth_Sessions;
with Auth_Limits;   use Auth_Limits;
with Auth_Login;    use Auth_Login;

procedure Login_Tests is
   W           : Worker;
   C           : Counters;
   F, Requests : Forms;
   Target      : Destination;
   T           : Store;
   OK          : Boolean;
   Result      : Outcome;
   Job, Stale  : Attempt;
   First       : constant Digest := (others => '1');
   Fresh       : constant Digest := (others => 'z');
   I           : Index;
   procedure Reject (S : String) is
   begin
      pragma Assert (Validated (S) = Root);
   end Reject;
begin
   Reject ("");
   Reject ("relative");
   Reject ("https://elsewhere");
   Reject ("//elsewhere");
   Reject ("/a//b");
   Reject ("/a/./b");
   Reject ("/a/..");
   Reject ("/../x");
   Reject ("/_auth");
   Reject ("/_AuTh/login");
   Reject ("/a@b");
   Reject ("/a\b");
   Reject ("/%2F");
   Reject ("/a?b");
   Reject ("/a#b");
   Reject ("/a" & ASCII.CR & ASCII.LF & "X");
   Reject ("/" & String'(1 .. Max_Length => 'a'));
   pragma
     Assert (Text (Validated ("/page-1/a_b~.html/")) = "/page-1/a_b~.html/");
   Offer (F, Login, First, 100);
   Consume (F, Logout, First, 100, OK, Target);
   pragma Assert (not OK);
   Consume (F, Login, First, 399, OK, Target);
   pragma Assert (OK);
   Consume (F, Login, First, 399, OK, Target);
   pragma Assert (not OK);
   Offer (F, Login, First, 100);
   Consume (F, Login, First, 400, OK, Target);
   pragma Assert (not OK);

   Offer (Requests, Login, Fresh, 100, Validated ("/paper/17"));
   Bind_Login (Requests, F, Fresh, First, 399);
   Consume (F, Login, First, 400, OK, Target);
   pragma Assert (OK and Text (Target) = "/paper/17");
   Bind_Login (Requests, F, Fresh, First, 399);
   Consume (F, Login, First, 400, OK, Target);
   pragma Assert (OK and Target = Root);
   Offer (Requests, Login, Fresh, 100, Validated ("/paper/17"));
   Bind_Login (Requests, F, Fresh, First, 400);
   Consume (F, Login, First, 400, OK, Target);
   pragma Assert (OK and Target = Root);

   for N in 1 .. 7 loop
      Charge (C, 0, 1, 70, OK);
      pragma Assert (OK = (N <= 6));
   end loop;
   Charge (C, 0, 1, 69, OK);
   pragma Assert (not OK);
   Charge (C, 0, 1, 130, OK);
   pragma Assert (OK);
   for N in 1 .. 12 loop
      Charge (C, N, 1, 130, OK);
      pragma Assert (OK = (N <= 11));
   end loop;
   for N in 1 .. 19 loop
      Charge (C, N mod 16, N + 1, 130, OK);
      pragma Assert (OK = (N <= 18));
   end loop;
   Start (W, C, 1, 1, First, 200, OK);
   pragma Assert (OK);
   Stale := W.Job;
   Start (W, C, 1, 2, First, 200, OK);
   pragma Assert (not OK);
   Finish (W, T, Stale, True, False, First, Fresh, 208, Result);
   pragma Assert (Result = Rejected and not W.Busy);
   Start (W, C, 1, 2, First, 210, OK);
   pragma Assert (OK);
   Job := W.Job;
   Finish (W, T, Stale, True, False, First, Fresh, 210, Result);
   pragma Assert (Result = Rejected and W.Busy);
   Finish (W, T, Job, True, False, First, First, 210, Result);
   pragma Assert (Result = Issued);
   Finish (W, T, Job, True, False, First, Fresh, 211, Result);
   pragma Assert (Result = Rejected);
   for N in 2 .. 5 loop
      Install (T, 1, (others => Character'Val (N)), 210, I);
      pragma Assert ((I /= 0) = (N < 5));
   end loop;
   Install (T, 2, First, 210, I);
   pragma Assert (I = 0);
   Start (W, C, 1, 2, First, 212, OK);
   Job := W.Job;
   Finish (W, T, Job, True, True, First, Fresh, 213, Result);
   pragma
     Assert (Result = Issued and Find (T, First) = 0 and Find (T, Fresh) /= 0);
end Login_Tests;
