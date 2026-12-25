with Ada.Strings.Fixed; use Ada.Strings.Fixed;
with Spark_Regpat;      use Spark_Regpat;
with Test_Checks;       use Test_Checks;

procedure Test_Regpat is
   procedure Trial
     (E, S   : String;
      Whole  : Match_Location;
      C1, C2 : Match_Location := No_Match;
      Flags  : Regexp_Flags := No_Flags;
      Lower  : Integer := -1;
      Upper  : Positive := Positive'Last)
   is
      P        : constant Pattern_Matcher :=
        Compile (Expression => E, Flags => Flags);
      M        : Match_Array (0 .. 2);
      Expected : constant Match_Array (0 .. 2) := [Whole, C1, C2];
      Pos      : constant Natural :=
        (if Whole = No_Match then S'First - 1 else Whole.First);
      Label    : constant String := "Regpat " & E & " on " & S;
   begin
      Match
        (Self       => P,
         Data       => S,
         Matches    => M,
         Data_First => Lower,
         Data_Last  => Upper);
      Check (M = Expected, Label & " got " & M'Image);
      Check
        (Match (P, S, Lower, Upper) = (Whole /= No_Match), Label & " Boolean");
      Check (Match (P, S, Lower, Upper) = Pos, Label & " index");
      if Flags = No_Flags then
         Match (E, S, M, P.Size, Lower, Upper);
         Check (M = Expected, Label & " one-shot");
         Check
           (Match (E, S, P.Size, Lower, Upper) = Pos,
            Label & " one-shot index");
         Check
           (Match (E, S, Data_First => Lower, Data_Last => Upper)
            = (Whole /= No_Match),
            Label & " one-shot Boolean");
      end if;
   end Trial;

   procedure Invalid (E : String) is
   begin
      declare
         P : constant Pattern_Matcher := Compile (E);
      begin
         Check
           (False,
            "Accepted expression of length" & E'Length'Image & P.Size'Image);
      end;
   exception
      when Expression_Error =>
         Check (True);
   end Invalid;

   Text     : constant String (8 .. 12) := "caaba";
   End_Text : constant String (Integer'Last - 2 .. Integer'Last) := "aab";
   Meta     : constant String := "^$|*+?{}[]()\.";
   Two      : constant String := "((?:a+?)(b))";
   P        : Pattern_Matcher (128);
   Small    : Pattern_Matcher (1);
   Query    : Pattern_Matcher (Auto_Size);
   Size     : Program_Size;
   Partial  : Match_Array (2 .. 3);
   Nothing  : Match_Array (1 .. 0);
begin
   --  The literal lookahead cases that exposed both original bugs.
   Trial ("^a{1,2}b$", "aaab", No_Match);
   Trial ("^a{1,2}?b$", "aaab", No_Match);
   Trial ("^a{1,2}?[b]$", "aaab", No_Match);
   Trial ("^a{1,2}?b$", "aab", (1, 3));
   Trial ("^a*?a$", "aa", (1, 2));
   Trial ("^a*?aa$", "aaa", (1, 3));
   Trial ("^a*?aaa$", 129 * "a", (1, 129));
   Trial ("^a*?aa\G", "aaaa", No_Match, Upper => 3);
   Trial ("^A*?AA$", "aaa", (1, 3), Flags => Case_Insensitive);
   Trial ("^a*?a$", "aa" & ASCII.LF & "a", (1, 2), Flags => Multiple_Lines);
   Trial ("^a*?a(a)?b$", "aaab", (1, 4), (3, 3));
   Trial ("^(a*?)a(a?)$", "aaaa", (1, 4), (1, 2), (4, 4));

   --  The mandatory literal is just outside a closing group. A failed
   --  candidate must still restore the old capture and respect the stride.
   Trial ("^(a{1,2}?)b$", "aaab", No_Match);
   Trial ("^(a{1,2}?)b$", "aab", (1, 3), (1, 2));
   Trial ("^(a*?)ba$", "bba", No_Match);
   Trial ("^(.+?)a\1$", "aaacaaaac", (1, 9), (1, 4));
   Trial ("^(ab)(\1*?)x$", "abababx", (1, 7), (1, 2), (3, 6));
   Trial ("^(ab)(\1*)b$", "ababab", No_Match);
   Trial ("^(a*?){2}b$", "aaaab", (1, 5), (1, 4));
   Trial ("^(.*?)X$", "abcx", (1, 4), (1, 3), Flags => Case_Insensitive);
   Trial ("<(.*?)>", "<" & (4_096 * 'x') & ">", (1, 4_098), (2, 4_097));
   Trial ("<(.*?)>", "<" & (4_096 * 'x') & ">", No_Match, Upper => 4_097);
   Trial ("(a|aa)(b)$", "aab", (1, 3), (1, 2), (3, 3));
   Trial ("a(b)c|ab", "ab", (1, 2));
   Trial ("(a|ab)", "ab", (1, 1), (1, 1));
   Trial ("(ab|a)", "ab", (1, 2), (1, 2));
   Trial ("a|b", "ba", (1, 1));
   Trial ("(a)?(b)", "b", (1, 1), No_Match, (1, 1));
   Trial ("^(?:(a)b|a(c))$", "ac", (1, 2), No_Match, (2, 2));
   Trial ("(a*)b\1$", "aabaa", (1, 5), (1, 2));
   Trial ("(a*)b\1$", "b", (1, 1), (1, 0));
   Trial ("(a)?b\1$", "b", No_Match);
   Trial ("^([a-z]+)-\1$", "Ab-aB", (1, 5), (1, 2), Flags => Case_Insensitive);
   Trial ("^(ab)\1{2,3}?x$", "ababababx", (1, 9), (1, 2));
   Trial ("^(ab)\1{2,3}?x$", "abababababx", No_Match);
   Trial ("^(a|b)+\1$", "abb", (1, 3), (2, 2));
   Trial ("^((?:ab){1,2}?)(ab+)$", "abababb", (1, 7), (1, 4), (5, 7));
   Trial ("^((a)?b){2}$", "abb", (1, 3), (3, 3), (1, 1));
   Trial ("^(a?){3}$", "a", (1, 1), (2, 1));
   Trial ("^(?:a?)*b$", "aab", (1, 3));
   Trial ("()??", "", (1, 0));
   Trial ("()+", "", (1, 0), (1, 0));
   --  Match_Whilem exits at an empty iteration once the lower bound
   --  is met. Only the path beginning with "a" can set the reference.
   Trial ("^((a)??){1,2}\2", "aa", (1, 2), (2, 1), (1, 1));
   Trial ("(|a)b", "ab", (1, 2), (1, 1));
   Trial ("", "", (1, 0));
   Trial ("", Text, (8, 7));
   Trial ("$", Text, (13, 12));
   Trial ("\G", Text, (13, 12));
   Trial ("$\G", Text, (13, 12), Lower => 13);
   Trial ("\G", Text, No_Match, Upper => 11);
   Trial ("(\G)|z", Text, (13, 12), (13, 12));
   Trial ("\G", End_Text, No_Match);
   Trial ("^$", "", (1, 0));
   Trial ("(?:foo|bar)??", "bar", (1, 0));
   Trial ("a??", "aa", (1, 0));
   Trial ("a*?", "aa", (1, 0));
   Trial ("a+?", "aa", (1, 1));
   Trial ("a{2}?", "aaa", (1, 2));
   Trial ("a{1,}?", "aaa", (1, 1));
   Trial ("a{1,2}?", "aaa", (1, 1));
   Trial ("a{1,2}", "aaa", (1, 2));
   Trial ("a{0,0}b", "ab", (2, 2));
   Trial ("^a{0,0}?b", "ab", No_Match);
   Trial ("^a{32767}$", 32_767 * 'a', (1, 32_767));
   Trial ("^a{32767}$", 32_768 * 'a', No_Match);
   Trial ("^a{32767,}$", 32_768 * 'a', (1, 32_768));
   Trial ("[{][a-z]}", "{x}", (1, 3));
   Trial ("{abc}", "{abc}", (1, 5));
   Trial ("\b\w+\b", ".abc_1.", (2, 6));
   Trial ("a\Bb", "ab", (1, 2));
   Trial ("^\s+\d+\W\D\S\w$", " 12!a_7", (1, 7));
   Trial ("^[[:xdigit:]][[:alpha:]][[:^digit:]]$", "FQ!", (1, 3));
   Trial ("[^\dA-F]+", "xx1", (1, 2));
   Trial ("a.b", "a" & ASCII.LF & "b", No_Match);
   Trial ("a.b", "a" & ASCII.LF & "b", (1, 3), Flags => Single_Line);
   Trial
     ("^abc$",
      "x" & ASCII.LF & "ABC" & ASCII.LF & "y",
      (3, 5),
      Flags => Multiple_Lines or Case_Insensitive);
   Trial
     ("\Aabc\G", "x" & ASCII.LF & "abc", No_Match, Flags => Multiple_Lines);
   Trial ("^a", Text, No_Match, Lower => 9);
   Trial ("a$", Text, No_Match, Upper => 10);
   Trial ("a+", Text, (10, 10), Lower => 10, Upper => 11);
   Trial ("a+", Text, No_Match, Lower => 11, Upper => 10);
   Trial ("", Text, (11, 10), Lower => 11, Upper => 10);
   Trial ("", Text, No_Match, Lower => 12, Upper => 10);
   Trial ("^aab$", End_Text, (Integer'Last - 2, Integer'Last));
   Trial ("^aab$", "aab", (1, 3), Lower => Integer'First);
   Trial (Quote (Meta), "!" & Meta, (2, Meta'Length + 1));
   Check (Quote (Meta) = "\^\$\|\*\+\?\{\}\[\]\(\)\\\.");
   Check (Quote (Text) = Text and Quote ("") = "");

   --  All alignments of the eight-byte run scanner, with a shifted
   --  subject whose final byte has the largest representable index.
   for N in 0 .. 17 loop
      declare
         S : constant String (Positive'Last - N .. Positive'Last) :=
           N * 'a' & "b";
      begin
         Trial ("b", S, (Positive'Last, Positive'Last));
         Trial ("a*b$", S, (S'First, S'Last));
         Trial ("[b]", S, No_Match, Upper => Positive'Last - 1);
         Trial ("^.*", N * 'a' & ASCII.LF & "b", (1, N));
      end;
   end loop;

   --  A long class run can change representation after 128 matches.
   --  Check both sides of that boundary and the final possible index.
   declare
      S : String (Positive'Last - 1023 .. Positive'Last) := [others => 'a'];
   begin
      Trial ("^([a-z]+)$", S, (S'First, S'Last), (S'First, S'Last));
      Trial ("[a-z]+", S, (S'First, S'Last - 1), Upper => S'Last - 1);
      for I in 127 .. 129 loop
         S (S'First + I) := Character'Last;
         Trial ("^[a-z]*", S, (S'First, S'First + I - 1));
         S (S'First + I) := 'a';
      end loop;
      S (S'Last) := ASCII.NUL;
      Trial ("^([a-z]+).$", S, (S'First, S'Last), (S'First, S'Last - 1));
      Trial ("^[^!]+$", S, (S'First, S'Last));
   end;

   --  Missing bytes can rule out whole subtrees, but only when every
   --  path needs them. Include an alternative that bypasses the byte,
   --  a nullable group, and a required byte in a suspended continuation.
   Trial ("^(?:a|aa)*[b]$", 32 * 'a' & "c", No_Match);
   --  The last fixed byte may be close to the search window's edge.
   Trial ("needle", 512 * 'n' & "needle", (513, 518));
   Trial ("needle", 512 * 'n' & "needle", No_Match, Upper => 517);
   Trial ("n(eedle)", 512 * 'n' & "needle", (513, 518), (514, 518));
   Trial ("needle(\d+)", 300 * 'n' & "needleneedle42", (307, 314), (313, 314));
   Trial
     ("Needle", 300 * 'n' & "NEEDLE", (301, 306), Flags => Case_Insensitive);
   Trial ("ab|n", 512 * 'n', (1, 1));
   Trial ("^(a|aa)*[b]$", 64 * 'a' & "bc", No_Match);
   Trial
     ("^(a|aa)*[b]$",
      64 * 'a' & "b" & ASCII.LF & "c",
      (1, 65),
      (64, 64),
      Flags => Multiple_Lines);
   Trial
     ("^(a|aa)*[b]\G",
      64 * 'a' & "b" & ASCII.LF & "c",
      No_Match,
      Flags => Multiple_Lines);
   Trial ("^(a|aa)*[b]$", 64 * 'a' & "cb", No_Match);
   Trial ("^(ab|abab)*[x]$", 64 * "ab" & "cx", No_Match);
   Trial ("^(a+)+[b]$", 64 * 'a' & "cb", No_Match);
   Trial ("^(a|aa)*a{32}b$", 40 * 'a' & "b", (1, 41), (8, 8));
   Trial ("^(a|aa)*b\1$", 14 * 'a' & "baa", (1, 17), (13, 14));
   Trial ("^(?:a|aa)*[b]$", 32 * 'a' & "b", (1, 33));
   Trial ("^(?:a|aa)*[b]$", "ab", (1, 2), Flags => Case_Insensitive);
   Trial ("(?:a|aa)*[b]", End_Text, (Integer'Last - 2, Integer'Last));
   Trial ("^(?:[a-z]+q|[a-z]*x)$", "abx", (1, 3));
   Trial ("^(?:a*q)?[b]$", "b", (1, 1));
   Trial ("(?:a*q)(?:b+!)", "aaaQb!", (1, 6), Flags => Case_Insensitive);
   Trial ("(?:a*q)(?:b+!)", "aaaQb!", No_Match);
   Trial ("^(?:a*q|a+b+)$", "aaaabbbb", (1, 8));
   Trial ("(a+!)(?:b+|c+)", "aaa!bb", No_Match, Upper => 3);
   Trial ("(a+!)(?:b+|c+)", "xaaa!cc", (2, 7), (2, 5));
   Trial ("(a+!)|c", "c", (1, 1));
   Trial ("(a+!)?", "c", (1, 0));
   Trial ("^(a+!)([b]+!)$", "a!bb!", (1, 5), (1, 2), (3, 5));
   Trial ("(a+).*?\1$", "aaxxxaa", (1, 7), (1, 2));
   Trial
     ("^([a-z]+)(,[a-z]+)*$",
      63 * "abc," & "xyz",
      (1, 255),
      (1, 3),
      (252, 255));
   Trial ("^([a-z]+)(,[a-z]+)*,xyz$", "abc,def,xyz", (1, 11), (1, 3), (4, 7));
   Trial ("^((?:a|ab){2,3}?)b$", "ababb", (1, 5), (1, 4));
   Trial ("^((ab|a)+?)ab$", "abab", (1, 4), (1, 2), (1, 2));
   Trial ("^(.+?)([.])\1$", "ab.ab", (1, 5), (1, 2), (3, 3));
   Trial ("^(\w.*)\1+?$", "abcabcabc", (1, 9), (1, 3));
   Trial
     ("^([a-" & Character'Last & "])$", [1 => Character'Last], (1, 1), (1, 1));
   Trial ("^([a-" & Character'Last & "])$", "0", No_Match);
   Trial ("^([[:word:]])$", "_", (1, 1), (1, 1));
   Trial ("^[[:print:]]$", [1 => ASCII.DEL], No_Match);
   Trial ("^(a)(?:b)c\1$", "abca", (1, 4), (1, 1));
   Trial ("^" & 9 * "()" & "(x)\10$", "xx", (1, 2), (1, 0), (1, 0));

   --  Exercise the entire range of capture numbers, a program that
   --  exceeds the compiler's local buffer and storage at the API limit.
   declare
      E    : constant String := "^" & 254 * "()" & "(x)\255$";
      Many : constant Pattern_Matcher := Compile (E);
      M    : Match_Array (0 .. Max_Paren_Count);
      Long : constant Pattern_Matcher := Compile (Max_Program_Size * 'a');
   begin
      Check (Paren_Count (Many) = Max_Paren_Count);
      Match (Many, "xx", M);
      Check (M (0) = (1, 2) and M (Max_Paren_Count) = (1, 1));
      Check (for all I in 1 .. Max_Paren_Count - 1 => M (I) = (1, 0));
      Match (Many, "xy", M);
      Check (for all X of M => X = No_Match);
      Check (Long.Size = Max_Program_Size);
      Check (Match (Long, Max_Program_Size * 'a'));
      Check
        (not Match
               (Long, (Max_Program_Size - 1) * 'a' & "b", Data_First => 3));
   end;

   Check (not Match (Never_Match, "abc"));
   Check (not Match (P, "abc"), "default matcher");
   Compile (Matcher => Query, Expression => Two, Final_Code_Size => Size);
   Check (Size = Compile (Two).Size and not Match (Query, "ab"));
   Compile (Small, Two, Size, Error_When_Too_Small => False);
   Check (Size = Compile (Two).Size and not Match (Small, "ab"));
   begin
      Compile (Small, Two, Size);
      Check (False);
   exception
      when Storage_Error =>
         Check (True);
   end;
   begin
      Compile (Query, Two);
      Check (False);
   exception
      when Storage_Error =>
         Check (True);
   end;
   begin
      Match (Two, "ab", Partial, Size => Small.Size);
      Check (False);
   exception
      when Storage_Error =>
         Check (True);
   end;
   Compile (P, Two);
   Check (Paren_Count (Regexp => P) = 2);
   Match (P, Text, Partial);
   Check (Partial = [Match_Location'(11, 11), No_Match]);
   Match (P, Text, Nothing);
   --  Capture numbering restarts even if the same buffer previously
   --  held two captures. The reference must read the new first slot.
   Compile (P, "(b)\1", Size);
   Check (Paren_Count (P) = 1 and Match (P, "bb"));
   Compile (P, "x");
   Check (not Match (P, Text) and Paren_Count (P) = 0);
   Compile (P, "a", Case_Insensitive);
   Check (Match (P, "AA"));

   for J in Character loop
      if J /= ASCII.NUL then
         Check (Match (Quote ([1 => J]), [1 => J]), "quote " & J'Image);
      end if;
   end loop;
   for J in Character loop
      Check
        (Match ("[a-c0-9]", [1 => J]) = (J in 'a' .. 'c' | '0' .. '9'),
         "class " & J'Image);
   end loop;
   Invalid ("(");
   Invalid (")");
   Invalid ("*");
   Invalid ("a???");
   Invalid ("[abc");
   Invalid ("\");
   Invalid ("(?=a)");
   Invalid ("a{3,1}");
   Invalid ("a{32768}");
   Invalid ("a{0,32768}");
   Invalid ("a{" & 100 * '9' & "}");
   Invalid ("\256");
   Invalid (256 * "()");
   Invalid (32_768 * 'a');
end Test_Regpat;
