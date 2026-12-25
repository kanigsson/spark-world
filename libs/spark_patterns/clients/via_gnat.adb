--  Source compatibility exercise. No references to the replacement names.
with GNAT.Regexp;
with GNAT.Regpat; use GNAT.Regpat;

procedure Via_Gnat is
   R    : constant GNAT.Regexp.Regexp :=
     GNAT.Regexp.Compile
       (Pattern => "*.ad?", Glob => True, Case_Sensitive => False);
   F    : constant Regexp_Flags :=
     Case_Insensitive or Single_Line or Multiple_Lines;
   P    : constant Pattern_Matcher :=
     Compile (Expression => "(a*)b", Flags => F);
   Q    : Pattern_Matcher (P.Size);
   M    : Match_Array (0 .. Paren_Count (Regexp => P));
   Size : Program_Size;
   Pos  : Natural;
begin
   pragma Assert (Program_Size'Size = 16 and Regexp_Flags'Size = 8);
   pragma Assert (GNAT.Regexp.Match (S => "LIB.ADB", R => R));
   pragma Assert (Match (Self => P, Data => "AAB"));
   Compile
     (Matcher              => Q,
      Expression           => "(a*)b",
      Final_Code_Size      => Size,
      Flags                => F,
      Error_When_Too_Small => True);
   pragma Assert (Size = Q.Size);
   Compile (Matcher => Q, Expression => "(a*)b");
   Pos := Match (Self => Q, Data => "xaab", Data_First => 2, Data_Last => 4);
   pragma Assert (Pos = 2);
   Match (Self => Q, Data => "xaab", Matches => M);
   pragma Assert (M (0) = (2, 4) and M (1) = (2, 3));
   Match (Expression => "(a*)b", Data => "ab", Matches => M, Size => Size);
   pragma Assert (M (1) = (1, 1));
   Pos :=
     Match
       (Expression => Quote (Str => ".*"), Data => "x.*", Size => Auto_Size);
   pragma Assert (Pos = 2);
   pragma Assert (not Match (Expression => "^a{1,2}?b$", Data => "aaab"));
   pragma Assert (Match (Expression => "^a*?a$", Data => "aa"));
   pragma Assert (not Match (Self => Never_Match, Data => ""));
   Dump (Self => P);
   Dump (Self => Compile (Expression => "([a-z]+?)(?:x)\1"));
end Via_Gnat;
