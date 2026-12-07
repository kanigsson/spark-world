package Source_Syntax.Lexing
  with SPARK_Mode, Always_Terminates
is
   type Token_Kind is (Normal, Keyword, Number, Quoted, Comment);
   for Token_Kind'Size use 8;
   type Tokens is array (Tui.Text.Byte_Index range <>) of Token_Kind;
   procedure Highlight
     (Text : Tui.Text.Buffer; Lang : Language; Styles : out Tokens)
   with
     Pre =>
       Text'First = 1
       and then Text'Last = Text'Length
       and then Styles'First = 1
       and then Styles'Last = Text'Last;
end Source_Syntax.Lexing;
