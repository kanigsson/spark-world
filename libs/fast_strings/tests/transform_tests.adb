with Test_Rewriting;
with Test_Checks;        use Test_Checks;
with Fast_Strings.Paths; use Fast_Strings.Paths;

procedure Transform_Tests is
   High : constant String (Positive'Last - 5 .. Positive'Last) := "/a/b.c";
begin
   Start ("String transformations");
   Check (Trim_End ("") = "");
   Check (Trim_End ("///") = "/");
   Check (Trim_End ("a//b///") = "a//b");
   Check (Basename ("/") = "" and Dirname ("///") = "/");
   Check (Basename ("//a//b///") = "b" and Dirname ("//a//b///") = "//a");
   Check (Basename ("") = "" and Dirname ("a") = "");
   Check (Dirname ("/a") = "/");
   Check (Basename (High) = "b.c" and Dirname (High) = "/a");
   Check (Extension (High) = "c");
   Check (Extension ("/a.b/.profile") = "");
   Check (Extension ("a/b.tar.gz/") = "gz");
   Check (Extension ("a.") = "");
   Check (Join ("", "a") = "a" and Join ("b", "") = "b");
   Check (Join ("/old", "/new") = "/new");
   Check (Join ("a//", "b") = "a//b");
   Check (Join (High, "x") = "/a/b.c/x");
   Check (Join (Dirname (High), Basename (High)) = High);
   Check (Normalize ("") = ".");
   Check (Normalize (".//./") = ".");
   Check (Normalize ("a/..") = ".");
   Check (Normalize ("..//a/../../b/.") = "../../b");
   Check (Normalize ("/../../a//../b/") = "/b");
   Check (Normalize ("///") = "/");
   Check (Normalize ("//a/b/../c") = "/a/c");
   Check (Normalize ("a/../..") = "..");
   Check (Normalize ("a/.../.b") = "a/.../.b");
   Check (Normalize (High) = High);
   Test_Rewriting;
   Report;
end Transform_Tests;
