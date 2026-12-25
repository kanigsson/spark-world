--  Shared inputs for timing and storage measurements. Search in
--  GNAT.Regexp needs an equivalent expression for the entire record.
--  Regpat uses the greedy equivalent of the two faulty lazy cases.
with Ada.Strings.Fixed;

procedure Regex_Workloads
  (Source  : String;
   Compare :
     not null access procedure
       (Name, Pattern, Whole_Pattern, Data : String;
        Regpat_Pattern                     : String := "");
   Pairs   : Positive := 64)
is
   Short   : constant String :=
     Ada.Strings.Fixed."*"
       (64,
        "b"
        & ASCII.LF
        & "ab"
        & ASCII.LF
        & "aab"
        & ASCII.LF
        & "aaab"
        & ASCII.LF);
   Bounded : constant String := "a" & Ada.Strings.Fixed."*" (127, "a?") & "b";
begin
   Compare ("short", "^a{1,2}?b$", "aa?b", Short, "^a{1,2}b$");
   if Source'Length > 0 then
      Compare ("literal", "SPARK_Mode", ".*SPARK_Mode.*", Source);
      Compare
        ("alternation",
         "procedure|function",
         ".*(procedure|function).*",
         Source);
      Compare
        ("declaration",
         "^ +((procedure|function) +[A-Za-z][A-Za-z_0-9]*)",
         " +((procedure|function) +[A-Za-z][A-Za-z_0-9]*).*",
         Source);
      Compare ("keywords", "(is|begin|end) +", ".*(is|begin|end) +.*", Source);
      Compare
        ("four-words",
         "(procedure|function|package|type) +[A-Za-z]",
         ".*(procedure|function|package|type) +[A-Za-z].*",
         Source);
      Compare
        ("names",
         "[A-Z][A-Za-z_0-9]* +:",
         ".*[A-Z][A-Za-z_0-9]* +:.*",
         Source);
      Compare ("contains", "^.*procedure.*$", ".*procedure.*", Source);
      Compare ("digits", "[0-9]+", ".*[0-9]+.*", Source);
      Compare
        ("qualified",
         "([A-Za-z][A-Za-z_0-9]*\.)+[A-Za-z][A-Za-z_0-9]*",
         ".*([A-Za-z][A-Za-z_0-9]*\.)+[A-Za-z][A-Za-z_0-9]*.*",
         Source);
      Compare ("comments", "--.*(loop|match)", ".*--.*(loop|match).*", Source);
      Compare ("leading-digit", "^ *[0-9]+", " *[0-9]+.*", Source);
      --  Include a nullable prefix and deeper choices after an anchor.
      Compare
        ("components",
         "(([a-z]|[0-9])+[.:])+[A-Z]",
         ".*(([a-z]|[0-9])+[.:])+[A-Z].*",
         Source);
      Compare
        ("assign",
         "([a-zA-Z_][a-zA-Z_0-9]*|:) *:=",
         ".*([a-zA-Z_][a-zA-Z_0-9]*|:) *:=.*",
         Source);
      Compare ("class-pair", "[A-Z]|[0-9]", ".*([A-Z]|[0-9]).*", Source);
      Compare
        ("numbers", "[0-9]+([.][0-9]+)?", ".*[0-9]+([.][0-9]+)?.*", Source);
      Compare ("mixed-pair", "(a|[xA-Z0-9])bc", ".*(a|[xA-Z0-9])bc.*", Source);
      Compare
        ("longpre",
         "(procedure|function) [A-Z]",
         ".*(procedure|function) [A-Z].*",
         Source);
      Compare
        ("twokeys", " (if|else) .*then", ".* (if|else) .*then.*", Source);
      Compare
        ("mandatory-alt",
         ".*(Alphabet|Pattern)",
         ".*(Alphabet|Pattern).*",
         Source);
      Compare
        ("prefixes",
         "^ *(pragma|type|package|with) ",
         " *(pragma|type|package|with) .*",
         Source);
   end if;
   Compare ("needle", "needle", ".*needle.*", [1 .. 4090 => 'x'] & "needle");
   Compare
     ("near-miss", "needle", ".*needle.*", [1 .. 4090 => 'n'] & "needle");
   Compare ("bounded", "^a{1,128}b$", Bounded, [1 .. 96 => 'a'] & "b");
   Compare ("overlap", "^a*?a$", "a*a", [1 .. 128 => 'a'], "^a*a$");
   Compare
     ("group", "^([ab][ab])*c$", "([ab][ab])*c", [1 .. 128 => 'a'] & "c");
   Compare
     ("identifier",
      "^[A-Za-z][A-Za-z0-9_]*$",
      "[A-Za-z][A-Za-z0-9_]*",
      "Check" & [1 .. 4090 => 'a'] & "0");
   --  A second byte distinguishes the alternatives on both records.
   Compare
     ("ambiguous",
      "^(a|ab)*[c]$",
      "(a|ab)*[c]",
      Ada.Strings.Fixed."*" (Pairs, "ab") & "c");
   Compare
     ("late-failure",
      "^(a|ab)*[c]$",
      "(a|ab)*[c]",
      Ada.Strings.Fixed."*" (Pairs, "ab") & "dc");
   --  At an "ab" prefix the b could finish either the pair or the
   --  entire match. A direct failure needs the full simulator.
   Compare
     ("fallback",
      "^(ab|a)*[b]$",
      "(ab|a)*[b]",
      Ada.Strings.Fixed."*" (Pairs, "ab") & "db");
   --  The following alternatives all use the same alphabet. Check
   --  a wrong suffix, a wrong prefix, and an accepted record.
   Compare ("bad-end", "^(a|aa)*[b]$", "(a|aa)*[b]", [1 .. 16 => 'a'] & "c");
   Compare
     ("bad-prefix", "^(a|aa)*[b]$", "(a|aa)*[b]", [1 .. 16 => 'a'] & "cb");
   Compare
     ("overlap-hit", "^(a|aa)*[b]$", "(a|aa)*[b]", [1 .. 16 => 'a'] & "b");
   --  A unique delimiter, a counted word and a wide search
   --  with an optional prefix exercise different compilation paths.
   Compare
     ("prefix-bound",
      "^a{1,128}b",
      Bounded & ".*",
      [1 .. 96 => 'a'] & "b rest");
   Compare
     ("word-bound",
      "^(ab){1,48}c$",
      "ab" & Ada.Strings.Fixed."*" (47, "(ab)?") & "c",
      Ada.Strings.Fixed."*" (36, "ab") & "c");
   Compare
     ("wide",
      "a{0,64}[bc]d",
      ".*" & Ada.Strings.Fixed."*" (64, "a?") & "[bc]d.*",
      [1 .. 256 => 'a'] & "de");
   Compare
     ("fields",
      "^[^,]+,[^,]+$",
      "[^,]+,[^,]+",
      [1 .. 500 => 'a'] & "," & [1 .. 500 => 'b']);
   Compare
     ("list",
      "^[a-z]+(,[a-z]+)*$",
      "[a-z]+(,[a-z]+)*",
      Ada.Strings.Fixed."*" (63, "abc,") & "xyz");
   --  More word and class loops, including an overlapping suffix
   --  and lists of short and empty fields.
   Compare ("long-overlap", "^ab*b$", "ab*b", "a" & [1 .. 4096 => 'b']);
   Compare
     ("number-list",
      "^[0-9]+(:[0-9]+)*$",
      "[0-9]+(:[0-9]+)*",
      Ada.Strings.Fixed."*" (52, "34:") & "62");
   Compare
     ("empty-fields",
      "^([^,]*,)*[^,]*$",
      "([^,]*,)*[^,]*",
      Ada.Strings.Fixed."*" (20, "a1,bcd,,") & "bc");
   Compare
     ("mixed-loop",
      "^(a|bc)*d$",
      "(a|bc)*d",
      Ada.Strings.Fixed."*" (128, "abcaabc") & "d");
   Compare
     ("short-runs",
      "^([a-c][0-9]+)*$",
      "([a-c][0-9]+)*",
      Ada.Strings.Fixed."*" (62, "a3b456c5"));
   Compare
     ("word-loop",
      "^(abc)*def$",
      "(abc)*def",
      Ada.Strings.Fixed."*" (120, "abc") & "def");
end Regex_Workloads;
