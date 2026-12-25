with Ada.Strings.Fixed; use Ada.Strings.Fixed;
with GNAT.Regexp;
with Spark_Regexp;      use Spark_Regexp;
with Regexp_Syntax;
with Regexp_Tables;
with Test_Checks;       use Test_Checks;

procedure Test_Regexp is
   procedure Trial
     (Pattern, S     : String;
      Wanted         : Boolean;
      Glob           : Boolean := False;
      Case_Sensitive : Boolean := True;
      Compare        : Boolean := True)
   is
      R : constant Regexp := Compile (Pattern, Glob, Case_Sensitive);
   begin
      Check (Match (S, R) = Wanted, "regexp " & Pattern & " on " & S);
      if Compare then
         Check
           (GNAT.Regexp.Match
              (S, GNAT.Regexp.Compile (Pattern, Glob, Case_Sensitive))
            = Wanted,
            "GNAT.Regexp " & Pattern & " on " & S);
      end if;
   end Trial;

   procedure Invalid (Pattern : String; Glob : Boolean := False) is
      R : Regexp;
   begin
      R := Compile (Pattern, Glob);
      Check
        (False, "accepted invalid regexp " & Pattern & Match ("", R)'Image);
   exception
      when Error_In_Regexp =>
         Check (True);
   end Invalid;

   procedure Mode
     (Pattern : String; Want_Table : Boolean; Wide : Boolean := False)
   is
      W : constant Regexp_Syntax.Sentence :=
        Regexp_Syntax.Parse (Pattern, False, True);
      T : constant Regexp_Tables.Program :=
        Regexp_Tables.Build (W.Code (1 .. W.Length));
   begin
      Check
        (W.Valid and ((T.States > 0) = Want_Table) and T.Wide = Wide,
         "storage mode " & Pattern);
   end Mode;
   A, B : Regexp;
   S    : constant String (Integer'Last - 2 .. Integer'Last) := "aab";
begin
   begin
      Check (Match ("", A), "uninitialized");
      Check (False, "missed Constraint_Error");
   exception
      when Constraint_Error =>
         Check (True);
   end;

   A := Compile (Pattern => "a+b");
   B := A;
   A := Compile ("*.ad?", Glob => True, Case_Sensitive => False);
   Check (Match (R => A, S => "src/X.ADS") and not Match ("aab", A));
   Check (Match (S, B) and not Match ("X.ADS", B));
   Trial ("", "", True);
   Trial ("", "anything", True, Glob => True);
   Trial (".", [1 => ASCII.LF], True);
   Trial ("abc", "abcd", False);
   Trial ("a+b", "cab", False);
   Trial ("a+|b(c|d)*", "bcdcc", True);
   Trial ("(a?)*b", "aaaab", True);
   Trial ("(a?)+", "", True);
   Trial ("(a?)+", "ab", False);
   Trial ("([a-z]|[0-9])+Z?", "5a1zZ", True);
   Trial ("[a-c][^d-z]?", "cD", True);
   Trial ("[a-c][^d-z]?", "cD", False, Case_Sensitive => False);
   Trial ("\[\]\(\)\.\*\+\?\|\\", "[]().*+?|\", True);
   Trial ("a{1,3}", "a{1,3}", True);
   Trial ("^a$", "^a$", True);
   Trial ("*.{adb,ads}", "test.adb", True, True);
   Trial ("*.{adb,ads}", "test.ada", False, True);
   Trial ("foo{a,b}?x", "foob.x", True, True);
   Trial ("*{.adb,.ads}", "b.ADB", True, True, False);
   Trial ("[a-z]??.*", "a12.", True, True);
   Trial ("*.a\*b", "folder/file.a*b", True, True);
   Trial ("{d,{xy,z}}", "xy", True, True, Compare => False);
   Trial ("[a-c]", "B", True, True, False);
   Trial (S, "aab", True, Compare => False);
   Trial (63 * 'a' & "b*", 63 * 'a', True);
   Trial (127 * 'a' & "(a|b)", 127 * 'a' & "b", True);
   Trial (128 * 'a', 127 * 'a' & "b", False);
   Trial ("(a|b)*a" & 9 * "(a|b)", 10 * "b", False, Compare => False);
   Trial ("(a|b)*a" & 9 * "(a|b)", "a" & 9 * "b", True, Compare => False);
   Invalid ("a|");
   Invalid ("a*?");
   Invalid ("(ab");
   Invalid ("()");
   Invalid ("x)");
   Invalid ("a\");
   Invalid ("[");
   Invalid ("[^]");
   Invalid ("[]");
   Invalid ("[a-z-a]");
   Invalid ("{abc", True);
   Invalid ("a{}", True);
   Mode ("(a?)*b", True);
   Mode ("a+|ab*", True);
   Mode (63 * "a", True);
   Mode (64 * "a", False);
   Mode (63 * 'a' & "b*", True);
   Mode (255 * 'a' & "b+", True, Wide => True);
   Mode ("(a|b)*a" & 9 * "(a|b)", True, Wide => True);
   Mode ("(a|b)*a" & 12 * "(a|b)", False);
   Trial ("(a|b)*a" & 12 * "(a|b)", "a" & 12 * "b", True, Compare => False);
   Trial ("(a|b)*a" & 12 * "(a|b)", "b" & 12 * "a", False, Compare => False);
   Trial (16 * "(a|b)", 8 * "ab", True);
   Trial (16 * "(a|b)", 7 * "ab" & "ac", False);
   Trial (255 * 'a' & "b+", 255 * 'a' & "bbb", True);
   Trial (255 * 'a' & "b+", 256 * 'a', False);
   --  A flat program beyond the table limit. Exercise both ends of
   --  the live interval, optional skips, repeated positions and a gap.
   Trial (4094 * "a" & "b?c", 4094 * "a" & "c", True, Compare => False);
   Trial (4094 * "a" & "b?c", 4094 * "a" & "bbc", False, Compare => False);
   Trial (4094 * "a" & "b?c", 4094 * "a" & "bd", False, Compare => False);
   Trial
     ("a*" & 4094 * "b" & "c+",
      "aa" & 4094 * "b" & "cc",
      True,
      Compare => False);
   Trial
     ("a*" & 4094 * "b" & "c+", 4093 * "b" & "ccc", False, Compare => False);
   Trial (4095 * "a" & "b+", 4095 * "a" & "bb", True, Compare => False);
   Trial (4095 * "a" & "b+", 4095 * "a", False, Compare => False);
   Trial (4095 * "a" & "b*", 4095 * "a", True, Compare => False);
   Trial (4096 * "a?", "", True, Compare => False);
   Trial (4096 * "a?" & "b", "ab", True, Compare => False);
   Trial ("x+" & 4095 * "a?" & "b", "xxb", True, Compare => False);
   Trial ("x+" & 4095 * "a?" & "b", "xyb", False, Compare => False);
   Trial
     ("*" & 4095 * "x" & "?",
      "p" & 4095 * "x" & "y",
      True,
      True,
      Compare => False);
   Trial (4096 * "x" & "y*", "a", False, Compare => False);
end Test_Regexp;
