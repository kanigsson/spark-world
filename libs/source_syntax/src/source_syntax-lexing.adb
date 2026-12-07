package body Source_Syntax.Lexing
  with SPARK_Mode
is
   use type Tui.Text.Byte;
   use type Tui.Text.Buffer;
   function Matches_At
     (Text : Tui.Text.Buffer; Pos : Natural; Word : String) return Boolean
   with
     Pre  => Pos in Text'First .. Text'Last + 1,
     Post => (if Matches_At'Result then Word'Length <= Text'Last - Pos + 1)
   is
   begin
      if Word'Length > Text'Last - Pos + 1 then
         return False;
      end if;
      for I in Word'Range loop
         if Text (Pos + (I - Word'First)) /= Character'Pos (Word (I)) then
            return False;
         end if;
      end loop;
      return True;
   end Matches_At;

   function Quote_Bar (Text : Tui.Text.Buffer; From : Positive) return Natural
   with
     Pre  => From in Text'Range,
     Post =>
       (if Quote_Bar'Result > 0
        then
          Quote_Bar'Result in From + 1 .. Text'Last
          and then Text (Quote_Bar'Result) = 124)
   is
      P : Natural := From + 1;
   begin
      if Text (From) /= 123 then
         return 0;
      end if;
      while P <= Text'Last loop
         pragma Loop_Invariant (P in From + 1 .. Text'Last + 1);
         pragma Loop_Variant (Increases => P);
         if Text (P) = 124 then
            return P;
         elsif Text (P) not in 97 .. 122 and then Text (P) /= 95 then
            return 0;
         end if;
         P := P + 1;
      end loop;
      return 0;
   end Quote_Bar;

   procedure Highlight
     (Text : Tui.Text.Buffer; Lang : Language; Styles : out Tokens)
   is
      Pos : Natural := 1;
      procedure Paint (First, Last : Natural; Kind : Token_Kind)
      with
        Pre =>
          First in Text'Range
          and then Last in First .. Text'Last
          and then Styles'First = 1
          and then Styles'Last = Text'Last
      is
      begin
         for I in First .. Last loop
            Styles (I) := Kind;
         end loop;
      end Paint;

      --  Consume a string, retaining state over LF for multiline forms.
      procedure String_End
        (P : in out Natural; Quote : Tui.Text.Byte; Triple : Boolean)
      with
        Pre  =>
          Text'First = 1
          and then P in Text'Range
          and then Text (P) = Quote
          and then (if Triple then P + 2 <= Text'Last),
        Post => P > P'Old and then P <= Text'Last + 1
      is
         Delimiter : constant Positive := (if Triple then 3 else 1);
      begin
         P := P + Delimiter;
         while P <= Text'Last loop
            pragma Loop_Invariant (P in 1 .. Text'Last + 1);
            pragma Loop_Invariant (P > P'Loop_Entry - Delimiter);
            pragma Loop_Variant (Increases => P);
            if Text (P) = Quote then
               if Triple then
                  if P + 2 <= Text'Last
                    and then Text (P + 1) = Quote
                    and then Text (P + 2) = Quote
                  then
                     P := P + 3;
                     return;
                  else
                     P := P + 1;
                  end if;
               elsif Lang = Ada_Lang
                 and then P < Text'Last
                 and then Text (P + 1) = Quote
               then
                  P := P + 2;
               else
                  P := P + 1;
                  return;
               end if;
            elsif Lang /= Ada_Lang
              and then Text (P) = 92
              and then P < Text'Last
            then
               P := P + 2;
            elsif not Triple and then Lang = Python_Like and then Text (P) = 10
            then
               return;
            else
               P := P + 1;
            end if;
         end loop;
      end String_End;
      procedure Quoted_End (P : in out Natural)
      with
        Pre  => P in Text'Range and then Quote_Bar (Text, P) > 0,
        Post => P > P'Old and then P <= Text'Last + 1
      is
         Bar      : constant Natural := Quote_Bar (Text, P);
         Delim    : constant Natural := Bar - P - 1;
         Id_First : constant Positive := P + 1;
      begin
         P := Bar + 1;
         while P <= Text'Last loop
            pragma Loop_Invariant (P in Bar + 1 .. Text'Last + 1);
            pragma Loop_Variant (Increases => P);
            if Text (P) = 124
              and then Delim + 1 <= Text'Last - P
              and then Text (P + 1 .. P + Delim) = Text (Id_First .. Bar - 1)
              and then Text (P + Delim + 1) = 125
            then
               P := P + Delim + 2;
               return;
            end if;
            P := P + 1;
         end loop;
      end Quoted_End;
   begin
      Styles := (others => Normal);
      if Lang = Plain then
         return;
      end if;
      while Pos <= Text'Last loop
         pragma Loop_Invariant (Pos in 1 .. Text'Last + 1);
         pragma Loop_Variant (Increases => Pos);
         declare
            First : constant Positive := Pos;
         begin
            if Lang = OCaml_Lang and then Matches_At (Text, Pos, "(*") then
               declare
                  Depth : Natural := 1;
               begin
                  Pos := Pos + 2;
                  while Pos <= Text'Last and then Depth > 0 loop
                     pragma
                       Loop_Invariant
                         (Pos in First + 2 .. Text'Last + 1
                            and then Depth <= Pos);
                     pragma Loop_Variant (Increases => Pos);
                     if Matches_At (Text, Pos, "(*") then
                        Depth := Depth + 1;
                        Pos := Pos + 2;
                     elsif Matches_At (Text, Pos, "*)") then
                        Depth := Depth - 1;
                        Pos := Pos + 2;
                     elsif Quote_Bar (Text, Pos) > 0 then
                        Quoted_End (Pos);
                     elsif Text (Pos) = 34 then
                        String_End (Pos, 34, False);
                     else
                        Pos := Pos + 1;
                     end if;
                  end loop;
               end;
               Paint (First, Pos - 1, Comment);
            elsif Starts_Comment (Text, Pos, Lang) then
               while Pos <= Text'Last and then Text (Pos) /= 10 loop
                  pragma Loop_Invariant (Pos in First .. Text'Last + 1);
                  pragma Loop_Variant (Increases => Pos);
                  Pos := Pos + 1;
               end loop;
               Paint (First, Pos - 1, Comment);
            elsif Lang = OCaml_Lang and then Quote_Bar (Text, Pos) > 0 then
               Quoted_End (Pos);
               Paint (First, Pos - 1, Quoted);
            elsif Text (Pos) = 34
              or else (Lang = Python_Like and then Text (Pos) = 39)
              or else (Lang in Ada_Lang | OCaml_Lang
                       and then Text (Pos) = 39
                       and then Pos + 2 <= Text'Last
                       and then Text (Pos + 2) = 39)
            then
               declare
                  Q      : constant Tui.Text.Byte := Text (Pos);
                  Triple : constant Boolean :=
                    Lang = Python_Like
                    and then Pos + 2 <= Text'Last
                    and then Text (Pos + 1) = Q
                    and then Text (Pos + 2) = Q;
               begin
                  String_End (Pos, Q, Triple);
                  Paint (First, Pos - 1, Quoted);
               end;
            elsif Is_Identifier_Start (Text (Pos)) then
               Pos := Pos + 1;
               while Pos <= Text'Last and then Is_Identifier (Text (Pos)) loop
                  pragma Loop_Invariant (Pos in First + 1 .. Text'Last + 1);
                  pragma Loop_Variant (Increases => Pos);
                  Pos := Pos + 1;
               end loop;
               if Is_Keyword (Text, First, Pos - 1, Lang) then
                  Paint (First, Pos - 1, Keyword);
               end if;
            elsif Is_Digit (Text (Pos)) then
               Pos := Pos + 1;
               while Pos <= Text'Last
                 and then (Is_Identifier (Text (Pos))
                           or else Text (Pos) = 46
                           or else Text (Pos) = 35)
               loop
                  pragma Loop_Invariant (Pos in First + 1 .. Text'Last + 1);
                  pragma Loop_Variant (Increases => Pos);
                  Pos := Pos + 1;
               end loop;
               Paint (First, Pos - 1, Number);
            else
               Pos := Pos + 1;
            end if;
         end;
      end loop;
   end Highlight;
end Source_Syntax.Lexing;
