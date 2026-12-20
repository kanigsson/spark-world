with Test_Typed;
with Ini_Settings; use Ini_Settings;
with Test_Checks;  use Test_Checks;

procedure Settings_Tests is
   LF     : constant Character := ASCII.LF;
   Sample : constant String :=
     " ; header"
     & LF
     & "  # x"
     & LF
     & LF
     & " host = global"
     & ASCII.CR
     & LF
     & ASCII.HT
     & "[ server ]  "
     & LF
     & "host=one"
     & LF
     & "empty =  "
     & LF
     & "value= a = b ; # "
     & LF
     & "[other]"
     & LF
     & "host=two"
     & LF
     & "[server]"
     & LF
     & "host"
     & ASCII.HT
     & "= three";
   High   :
     constant String (Positive'Last - (Sample'Length - 1) .. Positive'Last) :=
       Sample;
   procedure Expect (Source, Section, Key, Expected : String) is
      R : constant Lookup_Result := Lookup (Source, Section, Key);
   begin
      Check (R.Status = Found and then Text (Source, R.Value) = Expected);
   end Expect;
   procedure Reject (Broken : String) is
      Prefix : constant String := "k=v" & LF;
   begin
      Check
        (Lookup (Prefix & Broken & LF & "oops", "", "k")
         = (Malformed, Prefix'Length));
   end Reject;
begin
   Start ("INI settings");
   Expect (Sample, "", "host", "global");
   Expect (Sample, "server", "host", "three");
   Expect (High, "server", "host", "three");
   Expect (High, "other", "host", "two");
   Expect (High, "server", "empty", "");
   Expect (High, "server", "value", "a = b ; #");
   Expect ("a=1" & LF & "a=2" & LF, "", "a", "2");
   Expect ("a=", "", "a", "");
   Expect ("a=" & ASCII.NUL, "", "a", "" & ASCII.NUL);
   Check (Lookup (High, "Server", "host").Status = Missing);
   Check (Lookup (High, "server", "Host").Status = Missing);
   Check (Lookup ("", "", "a").Status = Missing);
   Check (Lookup ("# ignore" & LF, "", "a").Status = Missing);
   Check (Lookup ("k=v" & LF & "[x]" & LF & "oops", "", "k") = (Malformed, 8));
   Reject ("[]");
   Reject ("[ ]");
   Reject ("[x");
   Reject ("[x] garbage");
   Reject ("[[x]]");
   Reject ("=value");
   Reject (" =");
   Reject ("no separator");
   Test_Typed;
   Report;
end Settings_Tests;
