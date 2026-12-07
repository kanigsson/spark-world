with Source_Syntax;        use Source_Syntax;
with Source_Syntax.Lexing; use Source_Syntax.Lexing;
with Tui.Text;
with Test_Checks;          use Test_Checks;

procedure Test_Syntax is
   procedure Expect
     (Text : String; Lang : Language; Pos : Positive; Kind : Token_Kind)
   is
      Bytes  : constant Tui.Text.Buffer := Tui.Text.To_Buffer (Text);
      Styles : Tokens (1 .. Bytes'Length);
   begin
      Highlight (Bytes, Lang, Styles);
      Check (Styles (Pos) = Kind, Text & " token" & Pos'Image);
   end Expect;
begin
   Start ("test_syntax");
   Expect ("procedure P with Pre => True; -- comment", Ada_Lang, 1, Keyword);
   Expect ("procedure P with Pre => True; -- comment", Ada_Lang, 18, Keyword);
   Expect ("-- hello", Ada_Lang, 5, Comment);
   Expect ("X'Image", Ada_Lang, 3, Normal);
   Expect ("'x'", Ada_Lang, 2, Quoted);
   Expect ("""hello""", Ada_Lang, 2, Quoted);
   Expect ("def f(): # c", Python_Like, 1, Keyword);
   Expect
     ("""""""x" & ASCII.LF & "class""""""" & ASCII.LF & "def",
      Python_Like,
      6,
      Quoted);
   Expect
     ("(* outer" & ASCII.LF & "(* nested *)" & ASCII.LF & "let *) let x = 42",
      OCaml_Lang,
      24,
      Comment);
   Expect ("let x = 42", OCaml_Lang, 1, Keyword);
   Expect ("let x = 42", OCaml_Lang, 9, Number);
   Expect ("plain", Plain, 1, Normal);
   Expect ("{text|let x = 1" & ASCII.LF & "|text} let", OCaml_Lang, 7, Quoted);
   Expect
     ("{text|let x = 1" & ASCII.LF & "|text} let", OCaml_Lang, 24, Keyword);
   Report;
end Test_Syntax;
