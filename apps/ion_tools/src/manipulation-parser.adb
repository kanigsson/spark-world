with Unicode_Text.UTF_8;

package body Manipulation.Parser
  with SPARK_Mode
is
   use Ion;
   use Stream_Types;
   use type Word;
   type Token_Kind is
     (End_Token,
      Identifier,
      Integer_Token,
      String_Token,
      Symbol_Token,
      Open_Paren,
      Close_Paren,
      Open_Brace,
      Close_Brace,
      Open_List,
      Close_List,
      Comma,
      Colon,
      Plus,
      Minus,
      Star,
      Slash,
      Percent,
      Eq,
      Ne,
      Lt,
      Le,
      Gt,
      Ge,
      And_Token,
      Or_Token,
      Not_Token);
   type Token is record
      Kind      : Token_Kind := End_Token;
      Text      : Label;
      Magnitude : Word := 0;
   end record;
   function Letter (C : Character) return Boolean
   is (C in 'a' .. 'z' | 'A' .. 'Z' | '_');
   function Digit (C : Character) return Boolean
   is (C in '0' .. '9');
   function Priority (K : Token_Kind) return Natural
   is (case K is
         when Or_Token               => 1,
         when And_Token              => 2,
         when Eq | Ne                => 3,
         when Lt | Le | Gt | Ge      => 4,
         when Plus | Minus           => 5,
         when Star | Slash | Percent => 6,
         when others                 => 0);
   function Binary_Kind (K : Token_Kind) return Expr_Kind
   is (case K is
         when Plus      => Add_Expr,
         when Minus     => Subtract_Expr,
         when Star      => Multiply_Expr,
         when Slash     => Divide_Expr,
         when Percent   => Modulo_Expr,
         when Eq        => Equal_Expr,
         when Ne        => Not_Equal_Expr,
         when Lt        => Less_Expr,
         when Le        => Less_Equal_Expr,
         when Gt        => Greater_Expr,
         when Ge        => Greater_Equal_Expr,
         when And_Token => And_Expr,
         when others    => Or_Expr);
   procedure Compile
     (Source : String;
      Mode   : Operation;
      P      : out Program;
      Status : out Status_Type)
   is
      Pos                 : Natural := 0;
      Current             : Token;
      N                   : Expr_ID;
      procedure Lex
      with
        Always_Terminates,
        Pre  => Pos <= Source'Length,
        Post =>
          Pos <= Source'Length
          and then Current.Magnitude <= Word (Long_Long_Integer'Last) + 1
      is
         C, Quote : Character;
         Closed   : Boolean := False;
         V        : Natural;
         function Char_At (Offset : Natural) return Character
         is (Source (Source'First + Offset))
         with Pre => Offset < Source'Length;
         procedure Add (C : Character) is
         begin
            if Current.Text.Length = Label_Capacity then
               Error (P, "token length limit", Status);
               Status := Resource_Limit;
            else
               Current.Text.Length := Current.Text.Length + 1;
               Current.Text.Data (Current.Text.Length) := C;
            end if;
         end Add;
      begin
         Current := (others => <>);
         while Pos < Source'Length
           and then Char_At (Pos)
                    in ' '
                     | Character'Val (9)
                     | Character'Val (10)
                     | Character'Val (13)
         loop
            pragma Loop_Invariant (Pos <= Source'Length);
            pragma Loop_Variant (Decreases => Source'Length - Pos);
            Pos := Pos + 1;
         end loop;
         if Pos = Source'Length then
            return;
         end if;
         C := Char_At (Pos);
         Pos := Pos + 1;
         if Letter (C) then
            Current.Kind := Identifier;
            Add (C);
            while Pos < Source'Length
              and then (Letter (Char_At (Pos))
                        or Digit (Char_At (Pos))
                        or Char_At (Pos) = '.')
            loop
               pragma Loop_Invariant (Pos <= Source'Length);
               pragma Loop_Variant (Decreases => Source'Length - Pos);
               Add (Char_At (Pos));
               Pos := Pos + 1;
            end loop;
            if Image (Current.Text) = "and" then
               Current.Kind := And_Token;
            elsif Image (Current.Text) = "or" then
               Current.Kind := Or_Token;
            elsif Image (Current.Text) = "not" then
               Current.Kind := Not_Token;
            end if;
         elsif Digit (C) then
            Current.Kind := Integer_Token;
            Current.Magnitude :=
              Word (Character'Pos (C) - Character'Pos ('0'));
            while Pos < Source'Length and then Digit (Char_At (Pos)) loop
               pragma
                 Loop_Invariant
                   (Pos <= Source'Length
                      and Current.Magnitude
                          <= Word (Long_Long_Integer'Last) + 1);
               pragma Loop_Variant (Decreases => Source'Length - Pos);
               V := Character'Pos (Char_At (Pos)) - Character'Pos ('0');
               if Current.Magnitude
                 > (Word (Long_Long_Integer'Last) + 1 - Word (V)) / 10
               then
                  Error
                    (P,
                     "integer literal exceeds 64-bit working range",
                     Status);
                  Status := Resource_Limit;
                  return;
               end if;
               Current.Magnitude := Current.Magnitude * 10 + Word (V);
               Pos := Pos + 1;
            end loop;
         elsif C in '"' | ''' then
            Quote := C;
            Current.Kind := (if C = '"' then String_Token else Symbol_Token);
            while Pos < Source'Length loop
               pragma Loop_Invariant (Pos <= Source'Length);
               pragma Loop_Variant (Decreases => Source'Length - Pos);
               C := Char_At (Pos);
               Pos := Pos + 1;
               if C = Quote then
                  Closed := True;
                  exit;
               end if;
               if C = '\' then
                  if Pos = Source'Length then
                     Error (P, "unterminated string escape", Status);
                     return;
                  end if;
                  C := Char_At (Pos);
                  Pos := Pos + 1;
                  case C is
                     when 'n'             =>
                        C := Character'Val (10);

                     when 'r'             =>
                        C := Character'Val (13);

                     when 't'             =>
                        C := Character'Val (9);

                     when '\' | '"' | ''' =>
                        null;

                     when others          =>
                        Error (P, "unsupported string escape", Status);
                        return;
                  end case;
               end if;
               Add (C);
               if Status /= OK then
                  return;
               end if;
            end loop;
            if not Closed then
               Error (P, "unterminated string", Status);
               return;
            end if;
            if not Unicode_Text.UTF_8.Is_Valid_UTF_8 (Image (Current.Text))
            then
               Error (P, "invalid UTF-8 literal", Status);
            end if;
         else
            case C is
               when '('                   =>
                  Current.Kind := Open_Paren;

               when ')'                   =>
                  Current.Kind := Close_Paren;

               when '{'                   =>
                  Current.Kind := Open_Brace;

               when '}'                   =>
                  Current.Kind := Close_Brace;

               when '['                   =>
                  Current.Kind := Open_List;

               when ']'                   =>
                  Current.Kind := Close_List;

               when ','                   =>
                  Current.Kind := Comma;

               when ':'                   =>
                  Current.Kind := Colon;

               when '+'                   =>
                  Current.Kind := Plus;

               when '-'                   =>
                  Current.Kind := Minus;

               when '*'                   =>
                  Current.Kind := Star;

               when '/'                   =>
                  Current.Kind := Slash;

               when '%'                   =>
                  Current.Kind := Percent;

               when '=' | '!' | '<' | '>' =>
                  Current.Kind :=
                    (case C is
                       when '='    => Eq,
                       when '!'    => Not_Token,
                       when '<'    => Lt,
                       when others => Gt);
                  if Pos < Source'Length and then Char_At (Pos) = '=' then
                     Pos := Pos + 1;
                     Current.Kind :=
                       (case C is
                          when '='    => Eq,
                          when '!'    => Ne,
                          when '<'    => Le,
                          when others => Ge);
                  elsif C = '=' then
                     Error (P, "use == for equality", Status);
                  end if;

               when '&' | '|'             =>
                  if Pos < Source'Length and then Char_At (Pos) = C then
                     Pos := Pos + 1;
                     Current.Kind := (if C = '&' then And_Token else Or_Token);
                  else
                     Error (P, "expected && or ||", Status);
                  end if;

               when others                =>
                  Error (P, "unexpected expression character", Status);
            end case;
         end if;
      end Lex;
      procedure Parse
        (Minimum : Natural; Depth : Natural; Result : out Expr_ID)
      with
        Pre                => Pos <= Source'Length,
        Post               => Pos <= Source'Length,
        Always_Terminates,
        Subprogram_Variant => (Decreases => Depth)
      is
         Left, Right, First, Last, Member : Expr_ID := 0;
         Item                             : Expr_Node;
         Op                               : Token_Kind;
         Name                             : Label;
         Height                           :
           Natural range 0 .. Max_Expression_Depth := 1;
         Is_Record                        : Boolean;
         procedure Add_Node (Node : Expr_Node; ID : out Expr_ID) is
         begin
            Append (P, Node, ID, Status);
         end Add_Node;
         procedure Combined
           (Kind : Expr_Kind; A, B : Expr_ID; ID : out Expr_ID)
         is
            H : Natural := 1;
         begin
            ID := 0;
            if A /= 0 then
               if P.Nodes (A).Height = Max_Expression_Depth then
                  Error (P, "expression depth limit", Status);
                  Status := Resource_Limit;
                  return;
               end if;
               H := Natural'Max (H, Natural (P.Nodes (A).Height) + 1);
            end if;
            if B /= 0 then
               if P.Nodes (B).Height = Max_Expression_Depth then
                  Error (P, "expression depth limit", Status);
                  Status := Resource_Limit;
                  return;
               end if;
               H := Natural'Max (H, Natural (P.Nodes (B).Height) + 1);
            end if;
            if H > Max_Expression_Depth then
               Error (P, "expression depth limit", Status);
               Status := Resource_Limit;
            else
               Add_Node
                 ((Kind   => Kind,
                   Left   => A,
                   Right  => B,
                   Height => H,
                   others => <>),
                  ID);
            end if;
         end Combined;
         procedure Unary (Kind : Expr_Kind; Value : Expr_ID; ID : out Expr_ID)
         is
         begin
            ID := 0;
            if Status /= OK then
               return;
            end if;
            if Value = 0 then
               Error (P, "missing unary operand", Status);
               return;
            end if;
            if P.Nodes (Value).Height = Max_Expression_Depth then
               Error (P, "expression depth limit", Status);
               Status := Resource_Limit;
               return;
            end if;
            Add_Node
              ((Kind   => Kind,
                Left   => Value,
                Height => P.Nodes (Value).Height + 1,
                others => <>),
               ID);
         end Unary;
      begin
         Result := 0;
         if Status /= OK then
            return;
         end if;
         if Depth = 0 then
            Error (P, "expression nesting limit", Status);
            Status := Resource_Limit;
            return;
         end if;
         case Current.Kind is
            when Minus                       =>
               Lex;
               if Current.Kind = Integer_Token then
                  Item.Kind := Int_Literal;
                  Item.Number :=
                    (if Current.Magnitude = Word (Long_Long_Integer'Last) + 1
                     then Long_Long_Integer'First
                     else -Long_Long_Integer (Current.Magnitude));
                  Add_Node (Item, Left);
                  Lex;
               else
                  Parse (7, Depth - 1, Right);
                  Unary (Negate_Expr, Right, Left);
               end if;

            when Not_Token                   =>
               Lex;
               Parse (7, Depth - 1, Right);
               Unary (Not_Expr, Right, Left);

            when Integer_Token               =>
               if Current.Magnitude > Word (Long_Long_Integer'Last) then
                  Error
                    (P,
                     "positive integer literal exceeds working range",
                     Status);
                  Status := Resource_Limit;
                  return;
               end if;
               Add_Node
                 ((Kind   => Int_Literal,
                   Number => Long_Long_Integer (Current.Magnitude),
                   others => <>),
                  Left);
               Lex;

            when String_Token | Symbol_Token =>
               Add_Node
                 ((Kind   =>
                     (if Current.Kind = String_Token
                      then String_Literal
                      else Symbol_Literal),
                   Text   => Current.Text,
                   others => <>),
                  Left);
               Lex;

            when Identifier                  =>
               Name := Current.Text;
               Lex;
               if Image (Name) = "has" and Current.Kind = Open_Paren then
                  Lex;
                  if Current.Kind /= Identifier then
                     Error (P, "has expects a field path", Status);
                     return;
                  end if;
                  Add_Node
                    ((Kind            => Has_Expr,
                      Text            => Current.Text,
                      Optional_Access => True,
                      others          => <>),
                     Left);
                  Lex;
                  if Current.Kind /= Close_Paren then
                     Error (P, "expected ) after has", Status);
                     return;
                  end if;
                  Lex;
               else
                  Item.Text := Name;
                  if Image (Name) in "true" | "false" then
                     Item.Kind := Bool_Literal;
                     Item.Bool := Image (Name) = "true";
                  elsif Image (Name) = "null" then
                     Item.Kind := Null_Literal;
                  elsif Image (Name) = "acc"
                    or else (Name.Length > 4
                             and then Name.Data (1 .. 4) = "acc.")
                  then
                     Item.Kind := Acc_Expr;
                  else
                     Item.Kind := Field_Expr;
                     if Image (Name) = "input" then
                        Item.Text := (others => <>);
                     elsif Name.Length > 6
                       and then Name.Data (1 .. 6) = "input."
                     then
                        Item.Text := L (Name.Data (7 .. Name.Length));
                     end if;
                  end if;
                  Add_Node (Item, Left);
               end if;

            when Open_Paren                  =>
               Lex;
               Parse (1, Depth - 1, Left);
               if Current.Kind /= Close_Paren then
                  Error (P, "expected )", Status);
                  return;
               end if;
               Lex;

            when Open_Brace | Open_List      =>
               Is_Record := Current.Kind = Open_Brace;
               Lex;
               for Step in 1 .. Max_Expressions loop
                  pragma Loop_Invariant (Pos <= Source'Length);
                  exit when
                    Status /= OK
                    or Current.Kind
                       = (if Is_Record then Close_Brace else Close_List);
                  Name := (others => <>);
                  if Is_Record then
                     if Current.Kind not in Identifier | String_Token then
                        Error (P, "expected record field name", Status);
                        return;
                     end if;
                     Name := Current.Text;
                     Lex;
                     if Current.Kind /= Colon then
                        Error (P, "expected :", Status);
                        return;
                     end if;
                     Lex;
                  end if;
                  Parse (1, Depth - 1, Right);
                  if Right /= 0 then
                     Height := Natural'Max (Height, P.Nodes (Right).Height);
                  end if;
                  Add_Node
                    ((Kind   => Member_Expr,
                      Left   => Right,
                      Text   => Name,
                      others => <>),
                     Member);
                  if First = 0 then
                     First := Member;
                  elsif Last /= 0 then
                     P.Nodes (Last).Next := Member;
                  end if;
                  Last := Member;
                  exit when Current.Kind /= Comma;
                  Lex;
               end loop;
               if Current.Kind
                 /= (if Is_Record then Close_Brace else Close_List)
               then
                  Error (P, "expected closing record/list delimiter", Status);
                  return;
               end if;
               Lex;
               if Height = Max_Expression_Depth then
                  Error (P, "expression depth limit", Status);
                  Status := Resource_Limit;
                  return;
               end if;
               Add_Node
                 ((Kind   => (if Is_Record then Record_Expr else List_Expr),
                   Left   => First,
                   Height => Height + 1,
                   others => <>),
                  Left);

            when others                      =>
               Error (P, "expected expression", Status);
               return;
         end case;
         for Step in 1 .. Max_Expressions loop
            pragma Loop_Invariant (Pos <= Source'Length);
            exit when
              Status /= OK
              or Priority (Current.Kind) < Minimum
              or Priority (Current.Kind) = 0;
            Op := Current.Kind;
            Lex;
            Parse (Priority (Op) + 1, Depth - 1, Right);
            Combined (Binary_Kind (Op), Left, Right, Member);
            Left := Member;
         end loop;
         Result := Left;
      end Parse;
      First, Last, Member : Expr_ID := 0;
   begin
      P := (Mode => Mode, others => <>);
      Status := OK;
      if Source'Length > 8_192 then
         Error (P, "expression byte limit", Status);
         Status := Resource_Limit;
         return;
      end if;
      Lex;
      if Mode in Require_Operation | Project_Operation then
         for Step in 1 .. Max_Expressions loop
            pragma Loop_Invariant (Pos <= Source'Length);
            exit when Status /= OK;
            if Current.Kind /= Identifier then
               Error (P, "expected comma-separated field paths", Status);
               return;
            end if;
            Append
              (P,
               (Kind            => Field_Expr,
                Text            => Current.Text,
                Optional_Access => True,
                others          => <>),
               N,
               Status);
            Append
              (P,
               (Kind            => Member_Expr,
                Text            => Current.Text,
                Left            => N,
                Optional_Access => True,
                others          => <>),
               Member,
               Status);
            if First = 0 then
               First := Member;
            elsif Last /= 0 then
               P.Nodes (Last).Next := Member;
            end if;
            Last := Member;
            Lex;
            exit when Current.Kind /= Comma;
            Lex;
         end loop;
         Append
           (P,
            (Kind => Record_Expr, Left => First, Height => 2, others => <>),
            N,
            Status);
         P.Root := N;
      else
         Parse (1, Max_Expression_Depth, N);
         P.Root := N;
      end if;
      if Current.Kind /= End_Token then
         Error (P, "unexpected trailing expression token", Status);
      end if;
   end Compile;
end Manipulation.Parser;
