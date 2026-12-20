with Test_Checks;            use Test_Checks;
with Fast_Strings.Rewriting; use Fast_Strings.Rewriting;

procedure Test_Rewriting is
   procedure Verify
     (Input, Needle, Replacement, Expected : String;
      Read                                 : Natural;
      Capacity                             : Natural := 32)
   is
      Output : String (Positive'Last - Capacity + 1 .. Positive'Last) :=
        [others => '#'];
      Stop   : Cursor;
   begin
      Replace_All (Input, Needle, Replacement, Output, Stop);
      Check (Stop = (Read, Expected'Length));
      Check (Slice (Output, 0, Stop.Written) = Expected);
      Check
        (for all K in Stop.Written .. Output'Length - 1 =>
           Output (Output'First + K) = '#');
   end Verify;
   S     : constant String (Positive'Last - 4 .. Positive'Last) := "ababa";
   Empty : String (12 .. 11);
   Stop  : Cursor;
begin
   Verify ("", "ab", "x", "", 0);
   Verify (S, "aba", "x", "xba", 5);
   Verify ("aaaaa", "aa", "b", "bba", 5);
   Verify ("aaaa", "a", "aa", "aaaaaaaa", 4);
   Verify ("baabaab", "aa", "", "bbb", 7);
   Verify ("abc", "abcd", "!", "abc", 3);
   Verify ("a" & ASCII.NUL & "b", "" & ASCII.NUL, "!", "a!b", 3);
   Verify ("aaabc", "ab", "WXYZ", "aa", 2, 5);
   Verify ("aaabc", "ab", "WXYZ", "aaWXYZ", 4, 6);
   Replace_All ("aabb", "aa", "", Empty, Stop);
   Check (Stop = (2, 0));
end Test_Rewriting;
