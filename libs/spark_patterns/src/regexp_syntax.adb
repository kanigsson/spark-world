package body Regexp_Syntax
  with SPARK_Mode
is
   Blank : constant Symbol := (Bar, Once, [others => 0]);

   function Scan
     (Pattern : String; Glob, Sensitive : Boolean; C : Cursor) return Lexeme
   is
      K     : Natural := C.Offset + 1;
      Ch    : constant Character := Byte (Pattern, C.Offset);
      Error : constant Lexeme := (Blank, (K, 0, False, True));
      Depth : Natural := C.Depth;
      T     : Symbol := (Letter, Once, Empty);
   begin
      if (if Glob then Ch = '{' else Ch = '(') then
         return ((Open, Once, Empty), (K, Depth + 1, False, False));
      elsif (if Glob then Ch = ',' and Depth > 0 else Ch = '|') then
         if not Glob and then not C.After_Item then
            return Error;
         end if;
         return (Blank, (K, Depth, False, False));
      elsif (if Glob then Ch = '}' else Ch = ')') then
         if Depth = 0
           or else (not Glob and then not C.After_Item)
           or else (Glob
                    and then not C.After_Item
                    and then C.Offset > 0
                    and then Byte (Pattern, C.Offset - 1) = '{')
         then
            return Error;
         end if;
         Depth := Depth - 1;
         T.Op := Close;
      elsif Ch = '[' then
         declare
            B : constant Bracket :=
              Read
                (Pattern,
                 C.Offset,
                 (if Glob then Pattern_Bytes.Glob else Regular),
                 not Sensitive);
         begin
            if B.After = 0 then
               return Error;
            end if;
            K := B.After;
            T.Bytes := B.Bytes;
         end;
      elsif Ch = ']' or (not Glob and Ch in '?' | '+' | '*') then
         return Error;
      elsif Ch = '\' then
         if K = Pattern'Length then
            return Error;
         end if;
         T.Bytes := Single (Byte (Pattern, K), not Sensitive);
         K := K + 1;
      elsif Glob and then Ch = '*' then
         T.Bytes := Full;
         T.Repeat := Star;
      elsif (if Glob then Ch = '?' else Ch = '.') then
         T.Bytes := Full;
      else
         T.Bytes := Single (Ch, not Sensitive);
      end if;

      if not Glob and then K < Pattern'Length then
         T.Repeat :=
           (case Byte (Pattern, K) is
              when '?'    => Maybe,
              when '*'    => Star,
              when '+'    => Plus,
              when others => Once);
         if T.Repeat /= Once then
            K := K + 1;
         end if;
      end if;
      return (T, (K, Depth, True, False));
   end Scan;

   function Prefix
     (Pattern : String; Glob, Sensitive : Boolean; N : Natural) return Cursor
   is (if N = 0
       then Initial
       else
         (declare
            C : constant Cursor := Prefix (Pattern, Glob, Sensitive, N - 1);
          begin
            (if C.Error or C.Offset = Pattern'Length
             then C
             else Scan (Pattern, Glob, Sensitive, C).Tail)));

   function Count
     (Pattern : String; Glob, Sensitive : Boolean; N : Natural) return Natural
   is (if N = 0
       then 0
       else
         (declare
            C : constant Cursor := Prefix (Pattern, Glob, Sensitive, N - 1);
          begin
            (if C.Error or C.Offset = Pattern'Length
             then Count (Pattern, Glob, Sensitive, N - 1)
             else N)))
   with
     Ghost              => Static,
     Post               => Count'Result <= N,
     Subprogram_Variant => (Decreases => N);

   function Item_At
     (Pattern : String; Glob, Sensitive : Boolean; I : Positive) return Symbol
   is (declare
         C : constant Cursor := Prefix (Pattern, Glob, Sensitive, I - 1);
       begin
         (if C.Error or C.Offset = Pattern'Length
          then Blank
          else Scan (Pattern, Glob, Sensitive, C).Item))
   with Ghost => Static;

   function Reading
     (Pattern : String; Glob, Sensitive : Boolean) return Symbols
   is ([for I in 1 .. Count (Pattern, Glob, Sensitive, Pattern'Length) =>
          Item_At (Pattern, Glob, Sensitive, I)]);

   function At_Position
     (Pattern : String; Glob, Sensitive : Boolean; T : Symbol; I : Positive)
      return Boolean
   is (declare
         C : constant Cursor := Prefix (Pattern, Glob, Sensitive, I - 1);
       begin
         not C.Error
         and then C.Offset < Pattern'Length
         and then Scan (Pattern, Glob, Sensitive, C).Item = T)
   with
     Ghost    => Static,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Lemma_Token
     (Pattern         : String;
      Glob, Sensitive : Boolean;
      T               : Symbol;
      I               : Positive;
      C               : Cursor)
   with
     Ghost => Static,
     Pre   =>
       C = Prefix (Pattern, Glob, Sensitive, I - 1)
       and then not C.Error
       and then C.Offset < Pattern'Length
       and then T = Scan (Pattern, Glob, Sensitive, C).Item,
     Post  => At_Position (Pattern, Glob, Sensitive, T, I)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", At_Position);
   begin
      null;
   end Lemma_Token;

   function Derived
     (Pattern : String; Glob, Sensitive : Boolean; Code : Symbols)
      return Boolean
   is (Finished
         (Prefix (Pattern, Glob, Sensitive, Code'Length), Pattern'Length, Glob)
       and then (for all I in Code'Range =>
                   At_Position (Pattern, Glob, Sensitive, Code (I), I)));

   procedure Lemma_Same (L, R : Symbol)
   with Ghost => Static, Pre => L = R, Post => Equal_Symbols (L, R)
   is
   begin
      pragma Assert (L.Bytes = R.Bytes);
      pragma Assert (Identical (L.Bytes, R.Bytes));
   end Lemma_Same;

   procedure Reveal_Token
     (Pattern : String; Glob, Sensitive : Boolean; T : Symbol; I : Positive)
   with
     Ghost => Static,
     Pre   => At_Position (Pattern, Glob, Sensitive, T, I),
     Post  =>
       (not Prefix (Pattern, Glob, Sensitive, I - 1).Error
        and then Prefix (Pattern, Glob, Sensitive, I - 1).Offset
                 < Pattern'Length
        and then Equal_Symbols (T, Item_At (Pattern, Glob, Sensitive, I)))
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", At_Position);
   begin
      Lemma_Same (T, Item_At (Pattern, Glob, Sensitive, I));
   end Reveal_Token;

   procedure Lemma_Reading
     (Pattern : String; Glob, Sensitive : Boolean; Code : Symbols)
   is
      Text : constant Symbols := Reading (Pattern, Glob, Sensitive);
   begin
      if Code'Last > 0 then
         Reveal_Token (Pattern, Glob, Sensitive, Code (Code'Last), Code'Last);
      end if;
      for I in Code'Length .. Pattern'Length loop
         pragma
           Loop_Invariant
             (Prefix (Pattern, Glob, Sensitive, I).Offset = Pattern'Length);
         pragma
           Loop_Invariant (Count (Pattern, Glob, Sensitive, I) = Code'Length);
      end loop;
      pragma Assert (Text'Last = Code'Last);
      for I in Code'Range loop
         Reveal_Token (Pattern, Glob, Sensitive, Code (I), I);
         pragma
           Assert
             (Equal_Symbols (Text (I), Item_At (Pattern, Glob, Sensitive, I)));
         pragma Assert (Equal_Symbols (Text (I), Code (I)));
         pragma
           Loop_Invariant
             (for all J in 1 .. I => Equal_Symbols (Code (J), Text (J)));
      end loop;
   end Lemma_Reading;

   --  Once the scanner stops, further applications are the identity.
   procedure Lemma_Stop
     (Pattern : String; Glob, Sensitive : Boolean; N : Natural)
   with
     Ghost => Static,
     Pre   =>
       N <= Pattern'Length
       and then (Prefix (Pattern, Glob, Sensitive, N).Offset = Pattern'Length
                 or else Prefix (Pattern, Glob, Sensitive, N).Error),
     Post  =>
       Prefix (Pattern, Glob, Sensitive, N)
       = Prefix (Pattern, Glob, Sensitive, Pattern'Length)
   is
   begin
      for I in N .. Pattern'Length loop
         pragma
           Loop_Invariant
             (Prefix (Pattern, Glob, Sensitive, I)
                = Prefix (Pattern, Glob, Sensitive, N));
      end loop;
   end Lemma_Stop;

   function Parse (Pattern : String; Glob, Sensitive : Boolean) return Sentence
   is
      C : Cursor := Initial;
   begin
      return
         R : Sentence (Pattern'Length) :=
           (Pattern'Length, False, 0, [others => Blank])
      do
         while C.Offset < Pattern'Length and then not C.Error loop
            pragma Loop_Variant (Increases => C.Offset);
            pragma
              Loop_Invariant (C.Depth <= C.Offset and R.Length <= C.Offset);
            pragma
              Loop_Invariant
                (Static => C = Prefix (Pattern, Glob, Sensitive, R.Length));
            pragma
              Loop_Invariant
                (Static =>
                   (for all I in 1 .. R.Length =>
                      At_Position (Pattern, Glob, Sensitive, R.Code (I), I)));
            declare
               L : constant Lexeme := Scan (Pattern, Glob, Sensitive, C);
            begin
               R.Length := R.Length + 1;
               R.Code (R.Length) := L.Item;
               Lemma_Token
                 (Pattern, Glob, Sensitive, R.Code (R.Length), R.Length, C);
               C := L.Tail;
               pragma
                 Assert
                   (Static => C = Prefix (Pattern, Glob, Sensitive, R.Length));
            end;
         end loop;
         R.Valid := Finished (C, Pattern'Length, Glob);
         Lemma_Stop (Pattern, Glob, Sensitive, R.Length);
      end return;
   end Parse;
end Regexp_Syntax;
