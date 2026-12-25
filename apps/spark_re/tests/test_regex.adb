with Ada.Strings.Fixed;
with Ada.Text_IO;
with Regex;
with Spark_Re;
with Spark_Re_Trees;
with Spark_Re_Trees.Matching;
with Spark_Re_Trees.Matching.Testing;

procedure Test_Regex is
   use type Regex.Compile_Status;
   type Positive_Array is array (Positive range <>) of Positive;
   package Single is new Spark_Re (Max_Nodes => 1, Max_States => 1);
   package Tiny is new Spark_Re (Max_Nodes => 4, Max_States => 3);
   package Test_Trees is new Spark_Re_Trees (512);
   package Test_Matching is new Test_Trees.Matching (4_096);
   package Sparse_Tests is new Test_Matching.Testing;

   procedure Check_Capacity is
      Exact   : Regex.Program (6, 0);
      Short   : Regex.Program (5, 0);
      Minimal : Single.Program (1, 0);
      Shared  : Regex.Program (129, 1);
      Result  : Regex.Compile_Status;
   begin
      Regex.Compile ("^a{1,2}?b$", Exact, Result);
      if Result /= Regex.Success
        or else Regex.State_Count (Exact) /= Exact.Capacity
        or else not Regex.Search (Exact, "aab")
        or else Regex.Search (Exact, "aaab")
      then
         raise Program_Error with "exact program capacity";
      end if;
      --  Assigning a whole program can resize a variable declared
      --  with defaults. Compile itself must keep those capacities.
      declare
         Copy : Regex.Program := Exact;
      begin
         Regex.Compile ("[ac]", Copy, Result);
         if Result /= Regex.State_Limit
           or else Copy.Capacity /= Exact.Capacity
           or else Copy.Class_Capacity /= 0
           or else not Regex.Search (Exact, "aab")
         then
            raise Program_Error with "program copy or discriminants";
         end if;
         Regex.Compile ("^a*?a$", Copy, Result);
         if Result /= Regex.Success
           or else Copy.Capacity /= Exact.Capacity
           or else Copy.Class_Capacity /= 0
           or else not Regex.Full_Match (Copy, "aa")
         then
            raise Program_Error with "recompile a program copy";
         end if;
      end;
      Regex.Compile ("a", Short, Result);
      Regex.Compile ("^a{1,2}?b$", Short, Result);
      if Result /= Regex.State_Limit or else Regex.Search (Short, "a") then
         raise Program_Error with "short program retained old code";
      end if;
      Regex.Compile ("a*?a", Short, Result);
      if Result /= Regex.Success or else not Regex.Full_Match (Short, "aa")
      then
         raise Program_Error with "reuse after state limit";
      end if;
      Regex.Compile ("a*??", Short, Result);
      if Result /= Regex.Syntax_Error
        or else Regex.State_Count (Short) /= 0
        or else Regex.Full_Match (Short, "aa")
      then
         raise Program_Error with "invalid syntax retained old code";
      end if;
      if Regex.Capacity_For ("((a{255}){255}){255}").States
        /= Regex.Program_Capacity'Last
        or else Regex.Capacity_For ("((a{255}){255}){0}?").States /= 1
        or else Regex.Capacity_For ("(){0,2}?").States /= 3
        or else Tiny.Capacity_For ("a{4}").States /= Tiny.Program_Capacity'Last
      then
         raise Program_Error with "saturation or empty repetitions";
      end if;
      if Regex.Capacity_For ("[a-z]{128}?").Classes /= 0
        or else Regex.Capacity_For ("abc").Classes /= 0
        or else Regex.Capacity_For ("[x]").Classes /= 0
        or else Regex.Capacity_For ("[a-z][0-9][a-z]").Classes /= 0
        or else Regex.Capacity_For ("[a-zA-Z]x[a-zA-Z]").Classes /= 1
        or else Regex.Capacity_For ("[a-z_]x[A-Z_]").Classes /= 2
        or else Regex.Capacity_For ("[ac][bd][eg][fh][ca]").Classes /= 4
        or else Regex.Capacity_For ("[ac][bd][eg][fh][ik][ac]").Classes /= 6
        or else Regex.Capacity_For (".[^a]").Classes /= 0
        or else Regex.Capacity_For ("[ac][^ab]").Classes /= 2
      then
         raise Program_Error with "class sizing";
      end if;
      --  With a fixed start, the absolute end or the first occurrence
      --  of a unique delimiter can determine a single bounded run.
      --  Otherwise, keep the bounds in the NFA itself.
      if Regex.Capacity_For ("^a{1,128}?b$").States /= 6
        or else Regex.Capacity_For ("a{0,64}?[bc]d").States /= 5
        or else Regex.Capacity_For ("a{0,255}b").States /= 4
        or else Regex.Capacity_For ("(ab){0,64}?cd$").States /= 7
        or else Regex.Capacity_For ("a{0,255}").States /= 3
        or else Regex.Capacity_For ("^a{1,128}b$").States /= 6
        or else Regex.Capacity_For ("^a{0,64}?[a]{0,64}b$").States /= 6
        or else Regex.Capacity_For ("[ba]{0,64}[ab]{0,64}?c").States /= 4
        or else Regex.Capacity_For ("^a{1,128}?b").States /= 5
        or else Regex.Capacity_For ("^a{1,128}?a").States /= 258
        or else Regex.Capacity_For ("^ba{1,128}?b").States /= 259
        or else Regex.Capacity_For ("^([ab][ba])*?c").States /= 5
        or else Regex.Capacity_For ("^a{255}$").States /= 5
        or else Regex.Capacity_For ("^([ab][ab])*?c$").States /= 6
        or else Regex.Capacity_For ("^(a|aa)*?[b]$").States /= 6
        or else Regex.Capacity_For ("^a{4}?b{4}?$").States /= 11
        or else Regex.Capacity_For ("^(aa){4}?$").States /= 6
        or else Regex.Capacity_For ("^(ab){1,48}?c$").States /= 7
        or else Regex.Capacity_For ("^(ab|cd){4}?$").States /= 9
        or else Regex.Capacity_For ("^(a|ab){4}?$").States /= 19
        or else Regex.Capacity_For ("a{4}?$").States /= 6
        or else Regex.Capacity_For ("^a{4}?").States /= 6
      then
         raise Program_Error with "counted byte size";
      end if;
      Regex.Compile ("^a{1,128}?b$", Exact, Result);
      if Result /= Regex.Success
        or else Regex.Search (Exact, "b")
        or else not Regex.Search (Exact, "ab")
        or else Regex.Search (Exact, [1 .. 129 => 'a'] & "b")
      then
         raise Program_Error with "counted byte bounds";
      end if;
      Regex.Compile ("b", Exact, Result);
      if Result /= Regex.Success or else not Regex.Full_Match (Exact, "b") then
         raise Program_Error with "length guard survived recompilation";
      end if;
      Regex.Compile ("[a-z_]{128}?", Shared, Result);
      if Result /= Regex.Success
        or else not Regex.Full_Match (Shared, [1 .. 128 => 'a'])
        or else Regex.Full_Match (Shared, [1 .. 128 => 'A'])
      then
         raise Program_Error with "shared class mask";
      end if;
      Regex.Compile ("[ac][^ab]", Shared, Result);
      if Result /= Regex.State_Limit
        or else Regex.State_Count (Shared) /= 0
        or else Regex.Search (Shared, "bb")
      then
         raise Program_Error with "class capacity";
      end if;
      Regex.Compile ("[A-Z_]", Shared, Result);
      if Result /= Regex.Success
        or else not Regex.Search (Shared, "A")
        or else Regex.Search (Shared, "a")
      then
         raise Program_Error with "class reuse";
      end if;
      Single.Compile ("", Minimal, Result);
      if Result /= Regex.Success or else not Single.Full_Match (Minimal, "")
      then
         raise Program_Error with "one-state accept";
      end if;
      Single.Compile ("a", Minimal, Result);
      if Result /= Regex.State_Limit or else Single.Search (Minimal, "") then
         raise Program_Error with "one-state overflow";
      end if;
      --  Even the smallest syntax tree can hold a non-interval class.
      --  Only the separate state budget prevents this match.
      Single.Compile ("[ac]", Minimal, Result);
      if Result /= Regex.State_Limit
        or else Single.Capacity_For ("[ac]").Classes /= 1
      then
         raise Program_Error with "one-node class";
      end if;
   end Check_Capacity;

   procedure Check_Reuse is
      Code         : Regex.Program;
      Result       : Regex.Compile_Status;
      Found        : Boolean;
      Invalid_Work : Regex.Matcher (0);
   begin
      Regex.Initialize (Invalid_Work);
      Regex.Search_With (Code, "", Invalid_Work, Found);
      if Found then
         raise Program_Error with "invalid reused program accepted";
      end if;
      Regex.Compile ("a+", Code, Result);
      declare
         Work : Regex.Matcher (Regex.State_Count (Code));
         High : constant String (Integer'Last - 2 .. Integer'Last) := "aaa";
      begin
         Regex.Initialize (Work);
         Regex.Full_Match_With (Code, High, Work, Found);
         if not Found then
            raise Program_Error with "high-bound reused matching";
         end if;
         Regex.Compile ("b+", Code, Result);
         Regex.Search_With (Code, High, Work, Found);
         if Found then
            raise Program_Error with "stale states after recompilation";
         end if;
         Regex.Search_With (Code, "bbb", Work, Found);
         if not Found then
            raise Program_Error with "same-size program reuse";
         end if;
         Regex.Initialize (Work);
         Regex.Full_Match_With (Code, "", Work, Found);
         if Found then
            raise Program_Error with "explicit workspace reinitialization";
         end if;
      end;
      declare
         Small        : Tiny.Program;
         Small_Status : Tiny.Compile_Status;
      begin
         Tiny.Compile ("a", Small, Small_Status);
         if Small_Status /= Tiny.Success then
            raise Program_Error with "small-instance compilation";
         end if;
         declare
            Work : Tiny.Matcher (Tiny.State_Count (Small));
         begin
            Tiny.Initialize (Work);
            Tiny.Search_With (Small, "ba", Work, Found);
            if not Found then
               raise Program_Error with "small-instance reused search";
            end if;
            Tiny.Full_Match_With (Small, "ba", Work, Found);
            if Found then
               raise Program_Error with "small-instance reused whole match";
            end if;
         end;
      end;
   end Check_Reuse;
   P      : Regex.Program;
   Status : Regex.Compile_Status;
   T      : Tiny.Program;
   TS     : Tiny.Compile_Status;
   procedure Check_Workspace (Pattern : String; Direct : Boolean) is
   begin
      Regex.Compile (Pattern, P, Status);
      if Status /= Regex.Success
        or else Regex.Workspace_Size (P)
                /= (if Direct then 0 else Regex.State_Count (P))
      then
         raise Program_Error with "unexpected workspace for " & Pattern;
      end if;
   end Check_Workspace;

   procedure Check (Pattern, Text : String; Found, Whole : Boolean) is
      Budget : constant Regex.Program_Size := Regex.Capacity_For (Pattern);
      Sized  : Regex.Program (Budget.States, Budget.Classes);
   begin
      Regex.Compile (Pattern, P, Status);
      if Status /= Regex.Success
        or else Regex.State_Count (P) /= Sized.Capacity
      then
         raise Program_Error with "incorrect predicted capacity";
      end if;
      Regex.Compile (Pattern, Sized, Status);
      if Status /= Regex.Success
        or else Regex.Search (Sized, Text) /= Found
        or else Regex.Full_Match (Sized, Text) /= Whole
      then
         raise Program_Error with "exactly sized program";
      end if;
      pragma Assert (Regex.Search (P, Text) = Found);
      pragma Assert (Regex.Full_Match (P, Text) = Whole);
      declare
         Work   : Regex.Matcher (Regex.Workspace_Size (P));
         Actual : Boolean;
      begin
         Regex.Initialize (Work);
         for Pass in 1 .. 2 loop
            Regex.Search_With (P, Text, Work, Actual);
            if Actual /= Found then
               raise Program_Error with "reused search result";
            end if;
            Regex.Full_Match_With (P, Text, Work, Actual);
            if Actual /= Whole then
               raise Program_Error with "reused whole-match result";
            end if;
         end loop;
      end;
   end Check;
   procedure Reject (Pattern : String) is
   begin
      Regex.Compile (Pattern, P, Status);
      if Status /= Regex.Syntax_Error
        or else Regex.Capacity_For (Pattern).States /= 1
      then
         raise Program_Error with "sizing invalid pattern";
      end if;
      pragma Assert (not Regex.Is_Valid (P));
      pragma Assert (not Regex.Search (P, "anything"));
   end Reject;
   Offset_Pattern : constant String (17 .. 19) := "a+b";
   Offset_Text    : constant String (Integer'Last - 2 .. Integer'Last) :=
     "aab";
begin
   Sparse_Tests.Check_Stale_Indices;
   Check_Capacity;
   Check_Reuse;
   pragma Assert (not Regex.Search (P, "anything"));
   Check_Workspace ("", True);
   Check_Workspace ("$", True);
   Check_Workspace ("literal", True);
   Check_Workspace ("procedure|function", True);
   Check_Workspace ("^(a|b)(x|y)$", True);
   Check_Workspace ("(a|ab)", False);
   Check_Workspace ("^([ab]|[cd])$", True);
   Check_Workspace ("^([ab]|[bc])$", False);
   --  Unanchored searches with disjoint first bytes have no
   --  workspace, even when one or both branches start with a class.
   Check_Workspace ("[ab]|[cd]", True);
   Check_Workspace ("a|[xy]", True);
   Check_Workspace ("([ab]|[0-9])ab", True);
   Check_Workspace ("[ab]|[bc]", False);
   Check ("[ab]|[cd]", "", False, False);
   Check ("[ab]|[cd]", "xyz", False, False);
   Check ("[ab]|[^ab]", "!", True, True);
   Check ("[ab]|[^ab]", "", False, False);
   Check ("a|[xy]", "zzy", True, False);
   Check ("a|[xy]", "z", False, False);
   Check ("([ab]|[0-9])ab", "bab", True, True);
   Check ("([ab]|[0-9])ab", "x0ab", True, False);
   Check ("([ab]|[0-9])ab", "xab", False, False);
   Check ("([ab]|[bc])ab", "zbbab", True, False);
   Check_Workspace ("a{0,64}?[bc]d", True);
   Check ("procedure|function", " function ", True, False);
   Check ("procedure|function", "procedural", False, False);
   --  A leading repeat can be skipped in search even when its
   --  mandatory exit is a choice. It still matters for a whole match.
   Check (".*?(cat|dog)", "xxdog", True, True);
   Check ("a*?(cat|dog)", "xxdog", True, False);
   Check ("a*?(cat|dog)", "aaacat!", True, False);
   Check ("a*?([ab]|[cd])", "xyz", False, False);
   Check ("a*?([ab]|[cd])", "xxd", True, False);
   Check ("a*?(|dog)", "", True, True);
   Check ("a*?(^|dog)", "xx", True, False);
   Check ("(ab){0,2}?(dog|cat)$", "abababdog", True, False);
   --  Look through the choice at the end of a run. A nested
   --  alternative may still consume a byte in the run.
   Check ("^ *(pragma|type|package|with) ", "   package P", True, False);
   Check ("^ *(pragma|type|package|with) ", "   procedure P", False, False);
   --  A leading run cannot be skipped if its exit could accept
   --  the same byte, or could accept without consuming anything.
   Check ("^x*?xy", "xy", True, True);
   Check ("^x+?(xy|y)", "xxy", True, True);
   Check ("^x*?(y|)", "xq", True, False);
   Check ("^x*?(y|$)", "xxx", True, True);
   Check ("^x*?[x-y]z", "xxxz", True, True);
   Check ("^x+?(a|b|c|y)", "y", False, False);
   Check ("^x+?(a|b|c|y)", "xxxy", True, True);
   Check ("^a*?(b|ca|ab|d)$", "aaab", True, True);
   Check ("^a*?(b|ca|ab|d)$", "aaa", False, False);
   Check ("^a*?($|ca|ab|d)", "aa", True, True);
   Check ("^a*?(b|ca|^|d)", "aa", True, False);
   Check ("^a*?(b|c|d|e|f|g|h|ab)$", "aaab", True, True);
   Check ("^(a|b)(x|y)$", "by", True, True);
   Check ("^(a|b)(x|y)$", "ab", False, False);
   Check_Workspace ("^a{1,128}?b$", True);
   Check_Workspace ("^a*?a$", True);
   Check_Workspace ("^(ab)*?b$", True);
   Check_Workspace ("^([a-z][0-9]){1,48}?c$", True);
   Check_Workspace ("^[a-z][a-z]*?$", True);
   Check_Workspace ("^a*?ab", False);
   Check_Workspace ("a*?a$", True);
   Check_Workspace ("^(ab|a)c$", False);
   Check_Workspace ("^(a|ab)*?c$", False);
   Check_Workspace ("(a?)*?", False);
   Check ("", "", True, True);
   Check ("", "a", True, False);
   Check ("$", "abc", True, False);
   Check ("$a", "a", False, False);
   Check ("$^", "", True, True);
   Check ("$^", "ab", False, False);
   Check ("[a-z]*?$", "123", True, False);
   Check ("[a-z]*?b", "123ab!", True, False);
   Check ("[ac][bd][eg][fh][ca]", "adefa", True, True);
   Check ("[ac][bd][eg][fh][ca]", "adefb", False, False);
   Check ("[ab][cd][ef][gh][ba]", "acegb", True, True);
   Check ("[ab][cd][ef][gh][ba]", "acegh", False, False);
   Check ("[a-z][0-9][a-z]", "x9y", True, True);
   Check ("[a-z][0-9][a-z]", "x99", False, False);
   --  256 distinct two-byte classes and 255 concatenations fill
   --  the default mask table. Quote every byte, including brackets.
   declare
      Pattern : String (1 .. 6 * 256);
      Sample  : String (1 .. 256);
   begin
      for I in Sample'Range loop
         Sample (I) := Character'Val (I - 1);
         Pattern (6 * I - 5 .. 6 * I) :=
           "[\" & Sample (I) & "\" & Character'Val ((I + 1) mod 256) & "]";
      end loop;
      if Regex.Capacity_For (Pattern).Classes /= Regex.Class_Limit'Last then
         raise Program_Error with "class table bound";
      end if;
      Check (Pattern, Sample, True, True);
      Sample (Sample'Last) := '!';
      Check (Pattern, Sample, False, False);
   end;
   Check ("[a-z]*?b", "123ax!", False, False);
   --  For search, a leading optional path can be bypassed at the
   --  mandatory byte. Whole matches still have to cover the prefix.
   Check ("a{0,64}?[bc]d", [1 .. 64 => 'a'] & "bd", True, True);
   Check ("a{0,64}?[bc]d", [1 .. 65 => 'a'] & "cd", True, False);
   Check ("a{0,64}?[bc]d", "aaacx", False, False);
   --  Expanding all 255 copies would exceed the default state budget.
   Check ("(abcdefghijklmnopqrst){0,255}?z", "z", True, True);
   Check ("(abcdefghijklmnopqrst){0,255}?z", "abcdez", True, False);
   Check
     ("(abcdefghijklmnopqrst){0,255}?z",
      "abcdefghijklmnopqrstabcdefghijklmnopqrstz",
      True,
      True);
   Check ("a{0,255}", [1 .. 256 => 'a'], True, False);
   Check ("a{0,255}", [1 .. 255 => 'a'], True, True);
   Check ("a{0,64}?[bc]d$", "dbd", True, False);
   Check ("(ab){0,3}?cd$", "abababcd", True, True);
   Check ("(ab){0,3}?cd$", "ababababcd", True, False);
   Check ("(ab){0,3}?cd$", "abababcdx", False, False);
   Check ("(ab|cd){0,3}?x", "cdabcdx", True, True);
   Check ("(ab|cd){0,3}?x", "abcdbax", True, False);
   Check ("(ab|cd){0,3}?x", "cdabcdabx", True, False);
   Check ("(ab|cd){0,3}?x", "cdabcdba", False, False);
   Check ("[xy]{0,3}?$", "yz", True, False);
   Check ("[xy]{0,3}?$", "xyxy", True, False);
   Check ("[xy]{0,3}?$", "xyx", True, True);
   Check ("a*?bc", "b!aabc", True, False);
   Check (".*?hello", "helhello", True, True);
   Check ("^[^,]+?,[^,]+?$", "aa,bb", True, True);
   Check ("^[^,]+?,[^,]+?$", "aa,bb,", False, False);
   Check ("^[a-z]+?(,[a-z]+?)*?$", "one,two,x", True, True);
   Check ("^[a-z]+?(,[a-z]+?)*?$", "one,two,,x", False, False);
   Check ("^[a-z]+?[bx]$", "aaab", True, True);
   Check ("^[a-z]+?[bx]$", "aaac", False, False);
   --  Short programs can run out of steps in a long word. A failed
   --  direct attempt must leave nearby and distant starts available.
   for Length in 1 .. 40 loop
      declare
         Word : constant String (1 .. Length) := [others => 'a'];
      begin
         Check ("[a-z]+? +:", Word & " ! z :", True, False);
         Check ("[a-z]+? +:", Word & " !  :", False, False);
         Check ("[a-z]+? +:", "0" & Word & " :", True, False);
         Check ("(ab|a)*?b$", Word & "b", True, True);
      end;
   end loop;
   Check ("a|bc", "xbcx", True, False);
   --  A candidate can fail after the first byte or at an ambiguous split.
   Check ("^(ab|a)c$", "ac", True, True);
   Check ("^(a|aa)*[b]$", "aaaacb", False, False);
   Check ("^(a|aa)*[b]$", "aaaaab", True, True);
   Check ("^a$|^b$", "b", True, True);
   Check ("^ab?$", "a", True, True);
   Check ("a|b$", "ac", True, False);
   Check ("^a*?(b|c)", "aaaac!", True, False);
   Check ("^a*?ab", "aaaab", True, True);
   --  The exits a, i and q share a slot with y. Both a collision on
   --  the exit and the mandatory first byte still need checking.
   Check ("^x+?(a|i|q)$", "xxq", True, True);
   Check ("^x+?(a|i|q)$", "xxy", False, False);
   Check ("^x+?(a|i|q)$", "i", False, False);
   Check ("^x*?(a|i|q)$", "i", True, True);
   Check ("^a*?(^|$)", "aaa!", True, False);
   Check ("^a*?(^|$)", "aaaa", True, True);
   --  Scanning the second byte must recheck its predecessor, including
   --  overlapping candidates and cases where only the last pair matches.
   Check ("needle", [1 .. 4090 => 'n'] & "needle", True, False);
   Check ("[ab]x", "ax", True, True);
   Check ("[ab]x", "a", False, False);
   Check ("[ab]x", "acxcx", False, False);
   Check ("[ab]x", "acxcxbx", True, False);
   Check ("(is|begin|end) +", "  in begin ", True, False);
   Check ("(is|begin|end) +", "  in began ", False, False);
   Check ("((a|b)|(c|d))x", "acbxd", True, False);
   Check ("((a|b)|(c|d))x", "aaaadx", True, False);
   Check ("((a|b)|(c|d))x", "abcdfx", False, False);
   --  Initial byte sets are approximate. Include collisions on both
   --  bytes, an unbalanced choice and a branch with no required byte.
   Check ("is|begin|end", [1 => ')', 2 => '3'], False, False);
   Check ("is|begin|end", "i3)send", True, False);
   Check ("aa|bb|cc|dd", "acbd", False, False);
   Check ("aa|bb|cc|dd", "c", False, False);
   Check ("aa|bb|cc|dd", "abcdd", True, False);
   Check ("aa|bb|cc|dd|ee|ff", "ff", True, True);
   Check ("aa|bb|cc|d", "d", True, True);
   Check ("aa|bb|cc|$", "ab", True, False);
   --  A bypass must disable any proposed mandatory literal. Check
   --  adjacent pairs at the end and across the scan block boundary.
   Check ("(x|y)??ab", "ab", True, True);
   Check ("((x|y)??ab|z)", "z", True, True);
   Check ("(ab)*?c", "c", True, True);
   --  A key at the current position can fail the following split.
   --  A later occurrence can still complete the match.
   Check ("^a.*?a(b|c)", "axxac", True, True);
   Check ("^a.*?a(b|c)", "axxay", False, False);
   Check ("^.*?xy.*?$", "xzy", False, False);
   Check ("^.*?procedure.*?$", "pragma Pure", False, False);
   Check ("^.*?procedure.*?$", "pragma procedure X", True, True);
   Check ("^.*?procedure.*?$", "procedur", False, False);
   Check ("^.*?procedure.*?$", "procedurxprocedure", True, True);
   Check ("^.*?procedure.*?$", "procedurx", False, False);
   Check ("^a*?aaaaab$", "aaaaaab", True, True);
   Check ("^.*?x.*?y$", "xyxy", True, True);
   Check ("^.*?x.+?y$", "xy", False, False);
   Check ("^.*?xy.*?$", [1 .. 15 => 'z'] & "xy", True, True);
   Check ("a+?z", [1 .. 256 => 'a'] & "c", False, False);
   --  Even the next byte may leave both alternatives viable. A failed
   --  guess requires the simulator to retry from the original input.
   Check ("^(a|ab)b$", "ab", True, True);
   Check ("^(a|ab)b$", "abb", True, True);
   Check ("^(ab|a)b$", "ab", True, True);
   Check ("^(ab|a)*?b$", "ababdb", False, False);
   Check ("^(ab|a)*?b$", "abab", True, True);
   Check ("^(a|ab)*?c$", "ababc", True, True);
   Check ("^(a|ab)*?c$", "ababdc", False, False);
   Check ("abc", "xxaxaxxabc", True, False);
   Check ("xy", "yx", False, False);
   Check ("xx", "x", False, False);
   Check ("abc", [1 .. 15 => 'x'] & "ababc", True, False);
   Check ("abc", [1 .. 16 => 'x'] & "ababc", True, False);
   Check ("abc", [1 .. 17 => 'x'] & "abab", False, False);
   Check ("abc", "axxxxxxxaxxxxxxxab", False, False);
   Check ("a(bc|b)d", "abcdefabd", True, False);
   Check ("a+b", "aaaaaaaaaaaaab", True, True);
   Check ("^[ ]+(cat|dog)[ ]+[a-z]+", "  dog name?", True, False);
   Check ("^[ ]+(cat|dog)[ ]+[a-z]+", "  dog name", True, True);
   Check ("^a{1,128}?b$", [1 .. 96 => 'a'] & "b", True, True);
   Check ("^a{1,128}?b$", [1 .. 129 => 'a'] & "b", False, False);
   Check ("(ab|c)+d?", "abcabd", True, True);
   Check ("(a*)*", "aaa", True, True);
   Check ("(a?)*b", "aaa", False, False);
   Check ("(^|a)*b$", "xaaab", True, False);
   Check ("(^$)*", "a", True, False);
   Check ("(a|$)*", "aa", True, True);
   Check ("a($|b)*", "ab", True, True);
   Check ("($a|^b)*", "b", True, True);
   Check ("($a|^b)*", "ba", True, False);
   Check ("($a|^b)+", "ab", False, False);
   Check ("(a?|b?)*c", "abbac", True, True);
   Check ("(a?|b?)*c", "abba", False, False);
   Check ("((^|$)|())*x", "x", True, True);
   --  The first visit to the body of a plus is mandatory. Further
   --  visits return through the same split, including for lazy pluses.
   Tiny.Compile ("a+?", T, TS);
   if TS /= Tiny.Success
     or else Tiny.State_Count (T) /= 3
     or else Tiny.Search (T, "")
     or else not Tiny.Full_Match (T, "aa")
   then
      raise Program_Error with "plus in a three-state program";
   end if;
   declare
      Depth       : constant := 64;
      Nested      : constant String :=
        String'(1 .. Depth => '(')
        & "a"
        & Ada.Strings.Fixed."*" (Depth, ")+?");
      With_Suffix : constant String :=
        String'(1 .. Depth => '(')
        & "a"
        & Ada.Strings.Fixed."*" (Depth, "b)+?");
      Word        : constant String := "a" & String'(1 .. Depth => 'b');
   begin
      if Regex.Capacity_For (Nested).States /= 3
        or else Regex.Capacity_For (With_Suffix).States /= 2 * Depth + 2
        or else Regex.Capacity_For ("(a{2,}){3,255}?").States /= 10
        or else Regex.Capacity_For ("(a+){0,255}?").States /= 4
        or else Regex.Capacity_For ("(a+?){0}?").States /= 1
        or else Regex.Capacity_For ("(ab){3,}?").States /= 8
      then
         raise Program_Error with "duplicated unbounded loop body";
      end if;
      Check (Nested, "", False, False);
      Check (Nested, "xaa", True, False);
      Check (Nested, [1 .. 100 => 'a'], True, True);
      Check (With_Suffix, Word (1 .. Depth), False, False);
      Check (With_Suffix, Word & Word, True, True);
   end;
   Check ("(a{2,}){3,255}?", "aaaaa", False, False);
   Check ("(a{2,}){3,255}?", "aaaaaaa", True, True);
   Check ("(a{2,}){0,3}?", "a", True, False);
   Check ("(a{2,}){0,3}?", "aaaa", True, True);
   Check ("(a+?){0}?", "aa", True, False);
   Check ("(a*?)*?", "", True, True);
   Check ("((^|a)+?){2,5}?", "xa", True, False);
   Check ("((^|a)+?){2,5}?", "a", True, True);
   Check ("(ab){3,}?", "abab", False, False);
   Check ("(ab){3,}?", "abababab", True, True);
   Check ("(()+?)+?", "", True, True);
   Check ("(^|a)+?b$", "xb", False, False);
   Check ("(^|a)+?b$", "b", True, True);
   Check ("a(^|b)+?", "a", False, False);
   Check ("a($|b)+?", "a", True, True);
   --  A search can retry after a return to its entry. A whole match
   --  must follow the loop, even if the first exit would fail.
   Check ("a+?b$", "zaaab", True, False);
   Check ("a+?b$", "aaab", True, True);
   Check ("([a-c]+?[.:])+?[A-Z]", "abc.ab:X", True, True);
   Check ("([a-c]+?[.:])+?[A-Z]", "abc.ab:x", False, False);
   Check ("(ab|a)+?c$", "aabc", True, True);
   Check ("(ab|a)+?c$", "acbc", False, False);
   --  Mandatory empty copies retain absolute anchor conditions.
   Check ("(^$){2,}", "", True, True);
   Check ("(^$){2,}", "a", False, False);
   Check ("a(^){2}", "a", False, False);
   Check ("a($){2}", "a", True, True);
   Check ("(a?){2,3}", "", True, True);
   Check ("(a?){2,3}", "aaa", True, True);
   Check ("(a?){2,3}", "aaaa", True, False);
   Check ("(^|a){2,}", "a", True, True);
   Check ("(^|a){2,}", "xa", True, False);
   Check ("a{2,4}", "aaa", True, True);
   Check ("a{2,}", "aaaaa", True, True);
   Check ("a{0}", "", True, True);
   --  Laziness changes the order of candidate matches, never their bounds.
   Check ("^a{1,2}?b$", "b", False, False);
   Check ("^a{1,2}?b$", "ab", True, True);
   Check ("^a{1,2}?b$", "aab", True, True);
   Check ("^a{1,2}?b$", "aaab", False, False);
   Check ("^a{1,2}?[b]$", "aaab", False, False);
   Check ("^a*?a$", "aa", True, True);
   Check ("^a*?[a]$", "aa", True, True);
   --  A unique delimiter can bound the run even without an end
   --  anchor. Include both extremes of the byte range.
   Check ("^a{1,2}?b", "", False, False);
   Check ("^a{1,2}?b", "b", False, False);
   Check ("^a{1,2}?b", "aabbb", True, False);
   Check ("^a{1,2}?b", "aaab", False, False);
   Check ("^a{1,2}?b", [1 .. 10_000 => 'a'], False, False);
   Check ("^a{1,2}?a", "aaaa", True, False);
   Check ("^ba{1,2}?b", "baab", True, True);
   Check ("^a{0,2}?" & Character'First, "" & Character'First, True, True);
   Check ("^a{0,2}?" & Character'Last, "aaa" & Character'Last, False, False);
   Check ("^([ab][ba])*?c", "ababcx", True, False);
   Check ("^([ab][ba])*?c", "abacc", False, False);
   --  The length bounds count copies of the whole word. Repeating
   --  the first spelling is sufficient, but later words may differ.
   Check ("^(ab){1,3}?c$", "c", False, False);
   Check ("^(ab){1,3}?c$", "abc", True, True);
   Check ("^(ab){1,3}?c$", "ababac", False, False);
   Check ("^(ab){1,3}?c$", "abababc", True, True);
   Check ("^(ab){1,3}?c$", "ababababc", False, False);
   Check ("^(ab){1,3}?c", "abababc!", True, False);
   Check ("^(ab){1,3}?c", "ababababc", False, False);
   Check ("^x([a-z][0-9]){2,3}?xy$", "xa1b2xy", True, True);
   Check ("^x([a-z][0-9]){2,3}?xy$", "xa1b2ccxy", False, False);
   Check ("^(ab|cd){1,3}?c$", "cdabcdc", True, True);
   Check ("^(ab|cd){1,3}?c$", "acabc", False, False);
   Check ("^(a|ab){1,2}?c$", "ababc", True, True);
   Check ("^(a|ab){1,2}?c$", "aaac", False, False);
   Check ("^(ab)*?ab$", "abab", True, True);
   Check ("^(ab)*?ab$", "aab", False, False);
   Check ("^(ab)*?", "ababx", True, False);
   Check ("^(ab)*?", "abab", True, True);
   Check ("^([ab]c)+?d$", "acbcd", True, True);
   Check ("^([ab]c)+?d$", "acacd", True, True);
   --  A fully constrained suffix has a unique start, even on overlap.
   Check ("^a*?aa$", "a", False, False);
   Check ("^a*?aa$", "aa", True, True);
   Check ("^a*?aa$", "aaaaa", True, True);
   Check ("^[ab]*?[ab]$", "aaaba", True, True);
   Check ("^[ab]*?[ab]$", "aaca", False, False);
   Check ("^a{0,255}?c$", [1 .. 255 => 'a'] & "c", True, True);
   Check ("^a{0,255}?c$", [1 .. 256 => 'a'] & "c", False, False);
   Check ("^a{0,3}?$", "", True, True);
   Check ("[x]", "ax", True, False);
   Check ("[a-z]x[a-z]", "axb", True, True);
   Check ("[a-z]x[a-z]", "axB", False, False);
   Check ("[a-z]x[A-Z]", "axB", True, True);
   Check ("[a-z]x[A-Z]", "axb", False, False);
   Check ("^([ab][ab])*?c$", "c", True, True);
   Check ("^([ab][ab])*?c$", "abc", True, True);
   Check ("^([ab][ab])*?c$", "abac", False, False);
   Check ("^([ab][ab])*?c$", "aacc", False, False);
   Check ("^z(aaa)*?b$", "zaaaaaab", True, True);
   Check ("^z(aaa)*?b$", "zaaaaab", False, False);
   Check ("^(a|aa)*?[b]$", [1 .. 4097 => 'a'] & "b", True, True);
   Check ("^(aa|a)*?b$", "aacb", False, False);
   --  Neither alternative includes every one-byte word over its alphabet.
   Check ("^(aa|aaa)*?b$", "ab", False, False);
   Check ("^(aa|aaa)*?b$", "aaab", True, True);
   Check ("^(a|ab)*?b$", "bb", False, False);
   Check ("^(a|ab)*?b$", "abb", True, True);
   Check ("^([ab][ba])+?c$", "c", False, False);
   Check ("^([ab][ba])+?c$", "abc", True, True);
   Check ("^a{3}?$", "aa", False, False);
   Check ("^a{3}?$", "aaa", True, True);
   Check ("^a{3}?$", "aaaa", False, False);
   Check ("^a{3}?$", "aab", False, False);
   Check ("^a{255}?$", [1 .. 255 => 'a'], True, True);
   Check ("^a{255}?$", [1 .. 256 => 'a'], False, False);
   Check ("^a[ab]{0,4}?b$", Offset_Text, True, True);
   Check ("^a[ab]{0,4}?b$", "ab", True, True);
   Check ("^a[ab]{0,4}?b$", "abbabb", True, True);
   Check ("^a[ab]{0,4}?b$", "abbabbb", False, False);
   Check ("^a[ab]{0,4}?b$", "abcb", False, False);
   Check ("^.a{2,4}?[bc]$", "baac", True, True);
   Check ("^.a{2,4}?[bc]$", "bac", False, False);
   Check ("^a{1,4}?a{1,4}?$", "aaaaaaaa", True, True);
   Check ("^a{1,4}?a{1,4}?$", "aaaaaaaaa", False, False);
   --  Adjacent runs combine only when both alphabets agree and the
   --  resulting bounds are representable. Test both orders of greediness.
   Check ("^a{0,64}?[a]{0,64}b$", [1 .. 128 => 'a'] & "b", True, True);
   Check ("^a{0,64}[a]{0,64}?b$", [1 .. 129 => 'a'] & "b", False, False);
   Check ("[ba]{0,64}[ab]{0,64}?c", "dabc", True, False);
   Check ("[ba]{0,64}[ab]{0,64}?c", "abc", True, True);
   Check ("a{0}?a{0}", "", True, True);
   Check ("a{0}?a{0}", "a", True, False);
   Check ("a{2,}?a+?", "aa", False, False);
   Check ("a{2,}?a+?", "aaaa", True, True);
   Check ("^(ab|c)+[ad]{1,2}[da]{2,}?!$", "abcdda!", True, True);
   Check ("^(ab|c)+[ad]{1,2}[da]{2,}?!$", "caa!", False, False);
   Check ("^[ab]{1,2}?[bc]{1,2}$", "ca", False, False);
   Check ("^a{128}?a{128}$", [1 .. 256 => 'a'], True, True);
   Check ("^a{128}?a{128}$", [1 .. 255 => 'a'], False, False);
   Check ("^(aa){1,4}?$", "aaa", False, False);
   Check ("a{1,4}?$", "aaaaa", True, False);
   Check ("^a{1,4}?", "aaaaa", True, False);
   Check ("^ab??[xy]zz$", "ayzz", True, True);
   Check ("^ab??[xy]zz$", "abxzz", True, True);
   Check ("^ab??[xy]zz$", "abzzz", False, False);
   Check ("^a*?$", "", True, True);
   Check ("^a*?$", "b", False, False);
   --  Search may also stop before the end, or restart at a later byte.
   Check ("^a*?a", "aab", True, False);
   Check ("a*?a$", "baa", True, False);
   Check ("^.{1,2}?(a|b)$", "xya", True, True);
   Check ("^.{1,2}?(a|b)$", "xyza", False, False);
   Check ("^a+?a$", "a", False, False);
   Check ("a??a", "aa", True, True);
   Check ("(ab){2}?", "ababab", True, False);
   Check ("(a?){2,}?b", "b", True, True);
   Check ("\??", "?", True, True);
   Check ("[?]??", "??", True, False);
   Reject ("a???");
   Reject ("a*??");
   Reject ("a+?*");
   Reject ("a{1,2}??");
   Reject ("a{2,1}?");
   Reject ("a{256}?");
   Check ("[^a-c]+", "xyz", True, True);
   Check ("[]-]+", "]-", True, True);
   Check ("^ab$", "xab", False, False);
   Check ("^$", "", True, True);
   Check ("a$", "ab", False, False);
   Check ("()|a", "", True, True);
   Check (Offset_Pattern, Offset_Text, True, True);
   Check (".", [1 => ASCII.NUL], True, True);
   for Byte in Character loop
      --  Exercise every byte, including NUL, delimiters, high bytes and all
      --  class punctuation through the class escape path.
      Check ("[\" & Byte & "]", [1 => Byte], True, True);
      Check ("[^\" & Byte & "]", [1 => Byte], False, False);
      Check (".", [1 => Byte], True, True);
   end loop;
   --  Empty alternatives need 2 * Length + 1 nodes. Exercise both
   --  sides of the parser storage thresholds and the instance limits.
   for N of Positive_Array'(7, 8, 15, 16, 31, 32, 63, 64, 127, 128, 255) loop
      Check ([1 .. N => '|'], "", True, True);
   end loop;
   --  Exercise the last slots in each class buffer and the first
   --  pattern in the next buffer. The leading dots need no slots.
   for Length of Positive_Array'(7, 8, 15, 16, 31, 32, 63, 64, 127, 128) loop
      declare
         Dots : constant String (1 .. Length - 7) := [others => '.'];
         Pad  : constant String (Dots'Range) := [others => 'x'];
      begin
         Check (Dots & "[a][bd]", Pad & "ab", True, True);
         Check (Dots & "[a][bd]", Pad & "ac", False, False);
      end;
   end loop;
   --  256 leaves and one quantifier need exactly 512 nodes. A lazy
   --  suffix has no node cost. A second quantified atom does.
   Check ([1 .. 255 => 'a'] & "a??", [1 .. 255 => 'a'], True, True);
   Check ([1 .. 255 => '|'] & "a??", "", True, True);
   Regex.Compile ([1 .. 254 => 'a'] & "a?a??", P, Status);
   if Status /= Regex.Node_Limit then
      raise Program_Error with "too many nodes including quantifiers";
   end if;
   Regex.Compile ([1 .. 256 => '|'], P, Status);
   if Status /= Regex.Node_Limit then
      raise Program_Error with "too many empty alternatives";
   end if;
   Check ([1 .. 511 => '('] & "a" & [1 .. 511 => ')'], "a", True, True);
   Regex.Compile ([1 .. 512 => '('] & "a" & [1 .. 512 => ')'], P, Status);
   if Status /= Regex.Node_Limit then
      raise Program_Error with "too many nested groups";
   end if;
   Check ("|||", "", True, True);
   Check ("a||bc", "bc", True, True);
   Check ("(a|)b", "b", True, True);
   Check ("a()b", "ab", True, True);
   Check ("((|a)b|c)", "ab", True, True);
   Reject ("(|*)");
   Reject ("a{1}*");
   Reject ("(a))");
   Reject ("((a)");
   Tiny.Compile ("(((a)))", T, TS);
   pragma Assert (TS = Tiny.Success);
   pragma Assert (Tiny.Full_Match (T, "a"));
   Tiny.Compile ("((((a))))", T, TS);
   pragma Assert (TS = Tiny.Node_Limit);
   --  Lexical grammar boundaries: decimal saturation, leading zeros, and
   --  punctuation whose interpretation differs inside/outside a class.
   Check ("a{0002,0003}", "aaa", True, True);
   Check ("a{0002,}", "aaaa", True, True);
   Check ("a{255}", [1 .. 255 => 'a'], True, True);
   Check ("a{0,255}", "", True, True);
   Check ("a{" & String'(1 .. 300 => '0') & "2}", "aa", True, True);
   Check ("[a-cb-d]", "d", True, True);
   Check ("[^a-cb-d]", "d", False, False);
   Check ("[\--0]", "/", True, True);
   Check ("[\[-\]]", "\", True, True);
   Check ("[]]", "]", True, True);
   Check ("[-]", "-", True, True);
   Check ("[a-]", "-", True, True);
   Check ("[\^]", "^", True, True);
   Check ("\{", "{", True, True);
   for B in Character loop
      --  Raw byte order, including NUL and the highest byte, in a range.
      Check
        ("[\" & Character'First & "-\" & Character'Last & "]",
         [1 => B],
         True,
         True);
   end loop;
   Reject ("a{}");
   Reject ("a{,2}");
   Reject ("a{2,,3}");
   Reject ("a{2,1}");
   Reject ("a{256}");
   Reject ("a{0,256}");
   Reject ("a{0256,}");
   Reject ("a{" & String'(1 .. 300 => '9') & "}");
   Reject ("a{2x}");
   Reject ("a{2,3x}");
   Reject ("a{2,3");
   Reject ("[]");
   Reject ("[^");
   Reject ("[^]");
   Reject ("[a-\]");
   Reject ("[\]");
   Reject ("[b-a]");
   Reject ("[[.x.]]");
   Reject ("[[=x=]]");
   Reject ("[[:alpha:]]");
   Reject ("\a");
   Reject ("\");
   declare
      High_Class : constant String (Integer'Last - 4 .. Integer'Last) :=
        "[a-c]";
      High_Bound : constant String (Integer'Last - 5 .. Integer'Last) :=
        "a{2,3}";
      High_Lazy  : constant String (Integer'Last - 6 .. Integer'Last) :=
        "a{2,3}?";
      High_Text  : String (Integer'Last - 32 .. Integer'Last) :=
        [others => 'x'];
      High_Bad   : constant String (Integer'Last - 1 .. Integer'Last) := "[\";
   begin
      Check (High_Class, "b", True, True);
      Check (High_Bound, "aa", True, True);
      Check (High_Lazy, "aaa", True, True);
      Check ("y", High_Text, False, False);
      for I in High_Text'Range loop
         High_Text (I) := 'y';
         Check ("y", High_Text, True, False);
         Check ("xy", High_Text, I > High_Text'First, False);
         --  Exercise the first delimiter or either exit at every
         --  offset, including the ends of adjacent scan blocks.
         Check ("^[^y]*?y[^y]*?$", High_Text, True, True);
         Check ("^.*?(y|z)", High_Text, True, I = High_Text'Last);
         Check
           ("^.*?(z|y)$", High_Text, I = High_Text'Last, I = High_Text'Last);
         Check ("^.*?(z|w)", High_Text, False, False);
         Check
           ("^.*?xxxxxxxy.*?$",
            High_Text,
            I >= High_Text'First + 7,
            I >= High_Text'First + 7);
         Check ("[wx]y", High_Text, I > High_Text'First, False);
         Check ("[yz]|[ab]", High_Text, True, False);
         Check ("[yz]|a", High_Text, True, False);
         Check ("(ab|xy|zw)", High_Text, I > High_Text'First, False);
         --  One of two literal pairs, or a shared first byte.
         Check ("ab|xy", High_Text, I > High_Text'First, False);
         Check ("xy|ab", High_Text, I > High_Text'First, False);
         Check ("xy|yx", High_Text, True, False);
         Check ("xa|by", High_Text, False, False);
         Check ("x(a|y)", High_Text, I > High_Text'First, False);
         Check ("x(y|a)", High_Text, I > High_Text'First, False);
         --  Search may start at the last iteration of a byte loop.
         --  Whole matching still has to consume every leading byte.
         Check
           ("(a|x)+?y", High_Text, I > High_Text'First, I = High_Text'Last);
         Check ("x+?y", High_Text, I > High_Text'First, I = High_Text'Last);
         Check ("(a|x)+?x", High_Text, True, False);
         Check
           ("^.*?xy.*?$", High_Text, I > High_Text'First, I > High_Text'First);
         Check ("^x*?y$", High_Text, I = High_Text'Last, I = High_Text'Last);
         Check ("^x*?(a|b|c|y)", High_Text, True, I = High_Text'Last);
         Check
           ("^x+?(z|y)", High_Text, I > High_Text'First, I = High_Text'Last);
         Check ("^x*?xy", High_Text, I > High_Text'First, I = High_Text'Last);
         Check ("^x{0,16}?y", High_Text, I - High_Text'First <= 16, False);
         Check
           ("^x{2,32}?y",
            High_Text,
            I - High_Text'First >= 2,
            I = High_Text'Last);
         High_Text (I) := 'x';
      end loop;
      for N of Positive_Array'(15, 16, 17, 31, 32, 33) loop
         declare
            Piece : String renames
              High_Text (Integer'Last - (N - 1) .. Integer'Last);
         begin
            Check ("z|y", Piece, False, False);
            Piece (Piece'Last) := 'y';
            Check ("z|y", Piece, True, False);
            Check ("y|z", Piece, True, False);
            Piece (Piece'Last) := 'x';
         end;
      end loop;
      Reject (High_Bad);
   end;
   Tiny.Compile ("[ac][bd]", T, TS);
   if TS /= Tiny.Success
     or else not Tiny.Full_Match (T, "cd")
     or else Tiny.Full_Match (T, "dc")
   then
      raise Program_Error with "two classes in a full syntax buffer";
   end if;
   Tiny.Compile ("abc.", T, TS);
   pragma Assert (TS = Tiny.Node_Limit);
   Tiny.Compile ("abc[", T, TS);
   pragma Assert (TS = Tiny.Syntax_Error);
   --  The epsilon closure fills all three available worklist slots.
   Tiny.Compile ("a*", T, TS);
   pragma Assert (TS = Tiny.Success and Tiny.State_Count (T) = 3);
   pragma Assert (Tiny.Full_Match (T, ""));
   pragma Assert (Tiny.Full_Match (T, "aaaa"));
   pragma Assert (not Tiny.Full_Match (T, "b"));
   Tiny.Compile ("(|a)", T, TS);
   pragma Assert (TS = Tiny.Success and Tiny.State_Count (T) = 3);
   pragma Assert (Tiny.Search (T, "b"));
   pragma Assert (not Tiny.Full_Match (T, "b"));
   pragma Assert (Tiny.Full_Match (T, "a"));
   --  Reuse slots across many input positions, including an empty active set,
   --  converging byte transitions, nullable epsilon cycles, and late restart.
   Check ("^ab$", "acb", False, False);
   Check ("ab$", String'(1 .. 10_000 => 'x') & "ab", True, False);
   Check ("(a|a)*b", String'(1 .. 10_000 => 'a'), False, False);
   Check ("(a?|b?)*c$", String'(1 .. 10_000 => 'a') & "c", True, True);
   Check ("^a+$", String'(1 .. 10_000 => 'b'), False, False);
   Tiny.Compile ("a*", T, TS);
   pragma Assert (TS = Tiny.Success);
   pragma Assert (Tiny.Full_Match (T, String'(1 .. 10_000 => 'a')));
   pragma Assert (not Tiny.Full_Match (T, "ab"));
   pragma Assert (Tiny.Full_Match (T, "a"));
   declare
      High_Text : constant String (Integer'Last - 9_999 .. Integer'Last) :=
        [others => 'a'];
   begin
      Check ("^a+$", High_Text, True, True);
      for N of Positive_Array'(15, 16, 17, 31, 32, 33, 63, 64, 65, 128, 255)
      loop
         declare
            Data : String (Integer'Last - (N - 1) .. Integer'Last) :=
              [others => 'a'];
         begin
            Check ("^a{1,255}?$", Data, True, True);
            Data (Data'Last) := 'x';
            Check ("^a{1,255}?$", Data, False, False);
            Data (Data'Last) := 'a';
            Data (Data'First) := 'x';
            Check ("^a{1,255}?$", Data, False, False);
         end;
      end loop;
   end;
   --  The separator and its successor are both necessary. The first
   --  delimiter on the line need not be part of the match.
   Check ("(([a-z]|[0-9])+?[.:])+?[A-Z]", "a: 5.b:Z", True, False);
   Check ("(([a-z]|[0-9])+?[.:])+?[A-Z]", "a.3:Z", True, True);
   Check ("(([a-z]|[0-9])+?[.:])+?[A-Z]", "a.3:", False, False);
   Check ("(([a-z]|[0-9])+?[.:])+?[A-Z]", "a.3:z", False, False);

   --  A short suffix can use the same forced scans as an anchored
   --  match. A possible delimiter may fail its continuation.
   for N of Positive_Array'(63, 64, 65, 66, 127, 128, 129) loop
      declare
         Data : String (Integer'Last - (N - 1) .. Integer'Last) :=
           [others => 'x'];
      begin
         Data (Data'Last - 1 .. Data'Last) := ":z";
         Check ("[a-z][a-z_]*?:z", Data, True, True);
         Data (Data'First + 1) := ':';
         Check ("[a-z][a-z_]*?:z", Data, True, False);
         Data (Data'Last - 2) := '!';
         Check ("[a-z][a-z_]*?:z", Data, False, False);
      end;
   end loop;
   --  A long choice can fill the cache before the first iteration
   --  finishes. Distinguish the two t branches on their second byte.
   --  An inconclusive probe must still leave the sparse state intact.
   declare
      Row          : constant String :=
        "type if elsif then loop name when for ";
      Line         : constant String := Ada.Strings.Fixed."*" (4, Row);
      Data         : String (Integer'Last - Line'Length .. Integer'Last) :=
        Line & "z";
      Words        : constant String :=
        "((name|type|if|elsif|then|for|when|loop) )*?z";
      With_Overlap : constant String :=
        "^((name|type|if|elsif|then|for|when|loop|the) )*?z$";
   begin
      Check ("^" & Words & "$", Data, True, True);
      Check (Words, Data, True, True);
      Check (With_Overlap, Data, True, True);
      Data (Data'Last - Row'Length + 1) := 'h';
      Check ("^" & Words & "$", Data, False, False);
      Check (Words, Data, True, False);
      Check (With_Overlap, Data, False, False);
   end;

   --  Include a nullable branch and choices on both sides of the
   --  lookahead limit. A single remaining byte can still be enough.
   Check ("^(ab|ad|ae|af|ag|ah|ai|aj|ak|a)$", "a", True, True);
   Check ("^(ab|ad|ae|af|ag|ah|ai|aj|ak|a)$", "ab", True, True);
   Check ("^(ab|ad|ae|af|ag|ah|ai|aj|ak|a)$", "ac", False, False);
   Check ("^(a|()|ab|ac|ad|ae|af|ag|ah|ai)*?b$", "aaab", True, True);

   --  Exercise cached transitions on both sides of the length threshold.
   --  The last step must evaluate the end assertion.
   for N of Positive_Array'(95, 96, 97, 129, 256) loop
      declare
         Data : String (Integer'Last - (N - 1) .. Integer'Last) :=
           [others => 'a'];
         Even : constant Boolean := (N - 1) mod 2 = 0;
      begin
         Data (Data'Last) := 'd';
         Check ("^(aa|b)*?d$", Data, Even, Even);
         Check ("^(a|ab)*?d$", Data, True, True);
         Check ("^(a|ab)*?a", Data, True, False);
         Check ("^(a|ab)*?a$", Data, False, False);
         --  The two cases of the letter require different transitions.
         --  A second 'a' after an upper case 'A' cannot stand in for 'c'.
         Data (Data'First + 40) := 'A';
         Check ("^(a|Ac)*?d$", Data, False, False);
         Data (Data'First + 41) := 'c';
         Check ("^(a|Ac)*?d$", Data, True, True);
         for I in 0 .. 63 loop
            Data (Data'First + I) := Character'Val (I);
         end loop;
         Check ("^([^-]|-X)*?d$", Data, False, False);
         Data (Data'First + 46) := 'X';
         Check ("^([^-]|-X)*?d$", Data, True, True);

         --  After a b the next byte must be X, even when a different
         --  transition was used on the same input a few bytes earlier.
         Data := [others => 'a'];
         Data (Data'First .. Data'First + 5) := "aabXdb";
         Data (Data'Last) := 'z';
         Check ("^(a|bX|d)*?z$", Data, False, False);
         for I in 0 .. 11 loop
            Data (Data'First + 7 * I .. Data'First + 7 * I + 6) := "aabXdbX";
         end loop;
         Check ("^(a|bX|d)*?z$", Data, True, True);
         Data (Data'Last - 2) := 'b';
         Check ("^(a|bX|d)*?z$", Data, False, False);

         --  The first four classes realize fifteen different nonempty
         --  intersections on a through o. The next byte cannot receive a
         --  label and must still be tested by the sparse simulator.
         for I in 0 .. N - 2 loop
            Data (Data'First + I) :=
              Character'Val (Character'Pos ('a') + I mod 16);
         end loop;
         declare
            Pattern : constant String :=
              "^([acegikmo]|[bcfgjkno]|[defglmno]|[h-o]|p)*?z$";
         begin
            Check (Pattern, Data, True, True);
            Data (Data'First + 15) := 'q';
            Check (Pattern, Data, False, False);
         end;
      end;
   end loop;

   declare
      Data    : String (Integer'Last - 210 .. Integer'Last);
      Letter  : constant String := "([acegikmo]|[bcfgjkno]|[defglmno]|[h-o])";
      Triples : constant String := "^(" & Letter & Letter & Letter & ")*?z$";
   begin
      --  Distinct positions within a word need distinct state sets.
      --  Losing the current set when out of space would let b split a word.
      for Width of Positive_Array'(7, 15) loop
         declare
            Word    : constant String := [1 .. Width => 'a'];
            Pattern : constant String := "^(" & Word & "|b)*?z$";
         begin
            Data := [others => 'a'];
            Data (Data'Last) := 'z';
            Check (Pattern, Data, True, True);
            Data (Data'First + Width - 1) := 'b';
            Check (Pattern, Data, False, False);
         end;
      end loop;
      --  Three positions and eleven symbols give 33 different transitions
      --  before the first repeated pair. Stop caching after the first 32.
      for I in 0 .. 209 loop
         Data (Data'First + I) :=
           Character'Val (Character'Pos ('a') + I mod 11);
      end loop;
      Check (Triples, Data, True, True);
      Data (Data'First + 32) := 'q';
      Check (Triples, Data, False, False);
   end;

   declare
      Pairs : constant String :=
        "^(ab|ac|ad|ae|af|ag|ah|ai|aj|ak|al|am|an|ao|ap|aq|ar|as|at|au)*?";
      Data  : String (Integer'Last - 211 .. Integer'Last);
   begin
      --  One more literal crosses the 64-state threshold.
      for I in 0 .. 104 loop
         Data (Data'First + 2 * I .. Data'First + 2 * I + 1) := "ab";
      end loop;
      Data (Data'Last - 1 .. Data'Last) := "zz";
      Check (Pairs & "z$", Data (Data'First .. Data'Last - 1), True, True);
      Check (Pairs & "zz$", Data, True, True);
      Data (Data'Last - 2) := 'a';
      Check (Pairs & "z$", Data (Data'First .. Data'Last - 1), False, False);
      Check (Pairs & "zz$", Data, False, False);
   end;
   --  Exercise both sides of the long character class lookup threshold,
   --  including the last packed lookup and the first expanded lookup.
   for N of Positive_Array'(1_023, 1_024, 1_025, 1_026) loop
      declare
         Data : String (Integer'Last - (N - 1) .. Integer'Last) :=
           [others => 'x'];
      begin
         Data (Data'First + 32) := '9';
         Check ("^[a-z0-9]*?$", Data, True, True);
         for I of Positive_Array'(1, 32, 33, N) loop
            Data (Data'First + (I - 1)) := '!';
            Check ("^[a-z0-9]*?$", Data, False, False);
            Check ("^.*?$", Data, True, True);
            Data (Data'First + (I - 1)) := 'x';
         end loop;
         Data (Data'First) := '(';
         Data (Data'Last) := ')';
         Check ("^\([a-z]*?\)$", Data, True, True);
         Data (Data'Last - 1) := Character'Last;
         Check ("^\([a-z]*?\)$", Data, False, False);
      end;
   end loop;
   --  Interior skipping must retain first/final anchors and continuations.
   Check ("$", String'(1 .. 10_000 => 'x'), True, False);
   Check ("^$", String'(1 .. 10_000 => 'x'), False, False);
   Check ("a*$", String'(1 .. 10_000 => 'x'), True, False);
   Check ("^a*$", String'(1 .. 10_000 => 'x'), False, False);
   Check ("^za", "z" & String'(1 .. 10_000 => 'x') & "za", False, False);
   Check ("^a|z", "x" & String'(1 .. 10_000 => 'a') & "z", True, False);
   Check ("(^|$)z", String'(1 .. 10_000 => 'x') & "z", False, False);
   Check ("z($|a)", String'(1 .. 10_000 => 'x') & "z", True, False);
   Check ("a$", String'(1 .. 10_000 => 'x') & "ax", False, False);
   Check ("ab", String'(1 .. 10_000 => 'x') & "aab", True, False);
   Check ("(ab|ac)d", String'(1 .. 10_000 => 'x') & "acdx", True, False);
   Check ("a.*z", "a" & String'(1 .. 10_000 => 'x') & "z", True, True);
   declare
      Max_Word : constant String := [1 .. 254 => 'a'];
      --  Even though expansion would exceed 4,096 states, a single
      --  word and its loop fit, as does the largest byte count here.
      Copies   : String (Integer'Last - (254 * 255 - 1) .. Integer'Last) :=
        [others => 'a'];
   begin
      Check ("^(" & Max_Word & "){255}?$", Copies, True, True);
      Copies (Copies'Last) := 'b';
      Check ("^(" & Max_Word & "){255}?$", Copies, False, False);
   end;
   for Byte in Character loop
      declare
         Miss : constant Character := (if Byte = 'x' then 'y' else 'x');
      begin
         Check
           ("[\" & Byte & "]$", String'(1 .. 64 => Miss) & Byte, True, False);
      end;
   end loop;
   declare
      High_Skip  : String (Integer'Last - 10_000 .. Integer'Last) :=
        [others => 'x'];
      High_Empty : constant String (Integer'Last .. Integer'Last - 1) := "";
      Low_Empty  : constant String (1 .. Integer'First) := "";
   begin
      High_Skip (Integer'Last) := 'z';
      Check ("z$", High_Skip, True, False);
      --  A wildcard loop can skip only as far as its first possible
      --  exit. Cover literal, interval, mask and complemented tests.
      Check ("^.*?z", High_Skip, True, True);
      Check ("^.*?[a-w]", High_Skip, False, False);
      Check ("^.*?[qz]", High_Skip, True, True);
      Check ("^.*?(q|z)$", High_Skip, True, True);
      Check ("^.*?(q|w)$", High_Skip, False, False);
      Check ("^.*?[^x]", High_Skip, True, True);
      High_Skip (High_Skip'First) := 'z';
      Check ("^.*?z", High_Skip, True, True);
      High_Skip (High_Skip'Last) := 'x';
      Check ("^.*?z", High_Skip, True, False);
      Check ("^.*?(z|q)", High_Skip, True, False);
      Check ("^.*?q", High_Skip, False, False);
      Check ("^$", High_Empty, True, True);
      Check ("^[a-z0-9]*?$", Low_Empty, True, True);
      Check (Low_Empty, Low_Empty, True, True);
   end;
   Tiny.Compile ("abcd", T, TS);
   pragma Assert (TS = Tiny.Node_Limit);
   Tiny.Compile ("a{4}", T, TS);
   pragma Assert (TS = Tiny.State_Limit);
   pragma Assert (not Tiny.Is_Valid (T));
   pragma Assert (not Tiny.Search (T, "aaaa"));
   Regex.Compile ([1 .. Regex.Max_Pattern_Length + 1 => 'a'], P, Status);
   pragma Assert (Status = Regex.Pattern_Too_Long);
   Regex.Compile ("((){255}){255}", P, Status);
   pragma Assert (Status = Regex.Success);
   Regex.Compile ("(((){255}){255}){255}", P, Status);
   pragma Assert (Status = Regex.Expansion_Limit);
   Ada.Text_IO.Put_Line
     ("PASS: library contracts, offsets, capacities, and regex cases");
end Test_Regex;
