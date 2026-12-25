--  Test-only child so both the public answer and the private one-step
--  equations can be compared with Lean. Emit every edge, including the
--  alternatives a successful search never needs to visit.
with Ada.Text_IO;
with Pattern_Bytes;
with Regexp_Syntax;
with Regpat_Syntax;
with Spark_Regexp;
with Spark_Regpat.Atoms;
with Spark_Regpat.Codec;
with Spark_Regpat.Paths;
with Spark_Regpat.Rules;

procedure Spark_Regpat.Model_Traces is
   use Ada.Text_IO;

   procedure Emit (I : Natural) is
   begin
      Put (I'Image);
   end Emit;

   procedure Whole (Expression, Data : String; Glob, Sensitive : Boolean) is
      use Regexp_Syntax;
      Pattern : constant Spark_Regexp.Regexp :=
        Spark_Regexp.Compile (Expression, Glob, Sensitive);
      Tokens  : constant Sentence := Parse (Expression, Glob, Sensitive);
   begin
      Put ("R");
      Emit (Boolean'Pos (Spark_Regexp.Match (Data, Pattern)));
      Put ("|");
      for C of Data loop
         Emit (Character'Pos (C));
      end loop;
      for I in 1 .. Tokens.Length loop
         declare
            Sym : Symbol renames Tokens.Code (I);
         begin
            Put ("|");
            Emit (Kind'Pos (Sym.Op));
            Emit (Multiplier'Pos (Sym.Repeat));
            for C of Data loop
               if Pattern_Bytes.Contains (Sym.Bytes, C) then
                  Emit (Character'Pos (C));
               end if;
            end loop;
         end;
      end loop;
      New_Line;
   end Whole;

   procedure Ordered
     (Expression, Data : String;
      Flags            : Regexp_Flags := No_Flags;
      First            : Integer := -1;
      Last             : Positive := Positive'Last)
   is
      use Regpat_Syntax, Atoms, Paths, Rules;
      P    : constant Pattern_Matcher := Compile (Expression, Flags);
      W    : constant Span := Window (Data, First, Last);
      Base : constant Positive := Origin (Data);
      M    : Match_Array (0 .. P.Count);
      C    : Cursor := Start;

      procedure Group_Fields (T : Point) is
      begin
         Emit (T.PC);
         Emit (T.Closing);
         Emit (T.Tail);
         Emit (T.Stop);
         Emit (T.Slot);
         Emit (Boolean'Pos (T.Lazy));
         Emit (Natural (T.High));
         Emit (T.Low);
      end Group_Fields;

      procedure Walk (S : State) is
         T : Point renames S.Here;
         E : constant Edges := Expand (P, Data, W, S);

         procedure Child (J : Jump) is
            V : State := S;
         begin
            Apply (V, J);
            Walk (V);
         end Child;
      begin
         Emit (Decision'Pos (E.Kind));
         Emit (T.Pos);
         Emit (Paths.Form'Pos (T.Kind));
         case T.Kind is
            when Branch | Chain =>
               Emit (T.PC);
               Emit (T.Stop);

            when Group          =>
               Group_Fields (T);

            when Probe          =>
               Emit (T.PC);
               Emit (T.Stop);
               Emit (T.Goal);
               Emit (T.Step);
         end case;
         Put ("|");
         for I in reverse 1 .. S.Top loop
            Group_Fields (S.Frames (I));
            Emit (S.Frames (I).Pos);
         end loop;
         Put ("|");
         for X of S.Captures loop
            Emit (X.Lo);
            Emit (X.Hi);
         end loop;
         New_Line;
         if E.Kind in Single | Fork then
            Child (E.First);
         end if;
         if E.Kind = Fork then
            Child (E.Second);
         end if;
      end Walk;
   begin
      Match (P, Data, M, First, Last);
      Put ("P");
      Emit (W.Lo);
      Emit (W.Hi);
      Emit (P.Used);
      Emit (P.Peak);
      Emit (P.Count);
      Emit (Base);
      Emit (Positive'Last - Base);
      Emit (Boolean'Pos (P.Alternation));
      Put ("|");
      for Ch of Data loop
         Emit (Character'Pos (Pattern_Bytes.Fold (Ch, Caseless (Flags))));
      end loop;
      Put ("|");
      for X of M loop
         Emit (X.First);
         Emit (X.Last);
      end loop;
      while C.Offset < Expression'Length loop
         declare
            L : constant Lexeme := Scan (Expression, Caseless (Flags), C);
            H : Instruction renames L.Item.Head;
            A : constant Atom := (C.Used, H, None);
         begin
            if L.Tail.Error
              or else H /= Codec.Decode (P.Code, C.Used)
              or else (H.Op = Class
                       and then (for some Ch in Character =>
                                   Pattern_Bytes.Contains (L.Item.Bytes, Ch)
                                   /= Codec.Member (P.Code, C.Used, H, Ch)))
            then
               raise Program_Error with "token mismatch";
            end if;
            Put ("|");
            Emit (C.Used);
            Emit (Cost (H));
            Emit
              (case H.Op is
                 when Open      => 1,
                 when Close     => 2,
                 when Bar       => 3,
                 when Reference => 4,
                 when others    => 0);
            Emit (Character'Pos (H.Arg));
            Emit (H.Repeat.Low);
            Emit (H.Repeat.High);
            Emit (Boolean'Pos (H.Repeat.Lazy));
            Emit (Width (A));
            for I in W.Lo .. W.Hi loop
               if Accepts (P, A, Data, W, I) then
                  Emit (I);
               end if;
            end loop;
            C := L.Tail;
         end;
      end loop;
      New_Line;
      for I in W.Lo .. Natural'Min (W.Hi, Positive'Last - Base) loop
         Walk (Initial (P, I));
      end loop;
   end Ordered;

   procedure Examples (Data : String) is
   begin
      Whole ("", Data, False, True);
      Whole ("(a|b)*a?", Data, False, True);
      Whole ("((a?|b)+c)*", Data, False, False);
      Whole ("*[ab]?.{a,b}", Data, True, False);
      Whole ("{*,b}a", Data, True, True);
      Ordered ("", Data);
      Ordered ("^a{1,2}?b$", Data);
      Ordered ("^a*?a$", Data);
      Ordered ("^a{1,2}?[b]$", Data);
      Ordered ("^(a|aa)b$", Data);
      Ordered ("^((a)??){1,2}\2", Data);
      Ordered ("(?:a||b){0,3}?c", Data);
      Ordered ("(ab|a)*?\1+b", Data, Case_Insensitive);
      Ordered ("(a?)(b|a+)\1??", Data);
      Ordered ("(\b\w+?)\b", Data);
      Ordered ("[[:alpha:]0-9]+?(a+)$", Data, Case_Insensitive);
      Ordered ("^((a|b)*)?b$", Data);
      Ordered ("(?:^|a)*?(.)$", Data, Multiple_Lines);
      Ordered ("(.*?)(.?)$", Data, Single_Line);
   end Examples;

   Shifted : constant String (7 .. 11) := "xabaX";
   Extreme : constant String (Integer'Last - 1 .. Integer'Last) := "aa";
begin
   for I in 0 .. 30 loop
      declare
         Word :
           String
             (1
              .. (if I < 1
                  then 0
                  elsif I < 3
                  then 1
                  elsif I < 7
                  then 2
                  elsif I < 15
                  then 3
                  else 4));
      begin
         for J in Word'Range loop
            Word (J) :=
              (if ((I + 1) / 2**(J - 1)) mod 2 = 0 then 'a' else 'b');
         end loop;
         Examples (Word);
      end;
   end loop;
   Examples ("abA");
   Examples ("a" & ASCII.LF & "b");
   Examples ("1.a");
   Ordered ("(a)(b)\1", Shifted, No_Flags, 8, 10);
   Ordered ("\G", Extreme);
   Ordered ("(a*)$", Extreme);
   Ordered ("(ab)\1*?c", "abababc");
   Ordered ("(ab)\1*c", "ababab");
   Whole
     (String'(1 .. 63 => '(') & "a" & String'(1 .. 63 => ')'),
      "a",
      False,
      True);
end Spark_Regpat.Model_Traces;
