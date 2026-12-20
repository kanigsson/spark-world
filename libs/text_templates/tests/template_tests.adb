with Text_Templates;       use Text_Templates;
with Fast_Strings.Buffers; use Fast_Strings.Buffers;
with Test_Checks;          use Test_Checks;

procedure Template_Tests is
   Args  : constant Arguments (Positive'Last - 4 .. Positive'Last) :=
     [Arg ("{2}"),
      Arg (-42),
      Arg (True),
      Pad (Arg ("Q"), 3, Left),
      Pad (Arg (7), 4)];
   High  : constant String (Positive'Last - 2 .. Positive'Last) := "{2}";
   procedure Verify
     (Form, Expected : String;
      Expect         : Status := Ok;
      Consumed       : Natural := 0;
      Capacity       : Natural := 50)
   is
      Output : String (Positive'Last - (Capacity - 1) .. Positive'Last) :=
        [others => '#'];
      P      : Cursor;
      R      : Status;
   begin
      Format (Form, Args, Output, P, R);
      Check (Expect = R);
      Check (P.Consumed = (if Expect = Ok then Form'Length else Consumed));
      Check
        (P.Written = Expected'Length
         and then Slice (Output, 0, P.Written) = Expected);
      Check
        (for all K in P.Written .. Output'Length - 1 =>
           Output (Output'First + K) = '#');
   end Verify;
   Empty : String (1 .. 0);
   Pos   : Cursor;
   R     : Status;
begin
   Start ("Templates");
   Verify ("", "");
   Verify ("{{{2}}} {1} {3} {1}", "{-42} {2} true {2}");
   Verify ("a{4}|{5}z", "aQ  |   7z");
   Verify ("{{}}", "{}");
   Verify (High, "-42");
   Verify ("{02}", "-42");
   Verify ("{0}", "", Bad_Syntax);
   Verify ("{}", "", Bad_Syntax);
   Verify ("bad{", "bad", Bad_Syntax, 3);
   Verify ("a}", "a", Bad_Syntax, 1);
   Verify ("{2", "", Bad_Syntax);
   Verify ("{x}", "", Bad_Syntax);
   Verify ("{300000000000}", "", Bad_Syntax);
   Verify ("x{6}", "x", Missing_Argument, 1);
   Verify ("x{5}", "x", No_Space, 1, 4);
   Verify ("x{5}", "x   7", Ok, 0, 5);
   Check (Arg (Long_Long_Integer'First).Value = "-9223372036854775808");
   Check (Arg (False).Value = "false");
   Check (Pad (Arg ("long"), 1).Value = "long");
   Check (Pad (Arg ("!"), Field_Size'Last).Size = Field_Size'Last);
   Format ("{1}", [Arg ("")], Empty, Pos, R);
   Check (R = Ok and then Pos = (3, 0));
   Format ("{1}", [], Empty, Pos, R);
   Check (R = Missing_Argument and then Pos = Origin);
   Report;
end Template_Tests;
