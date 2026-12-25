package body Spark_Regpat.Compiler
  with SPARK_Mode
is
   function Present
     (Code : Tape; E : String; F : Regexp_Flags; I : Positive; Limit : Address)
      return Boolean
   is (declare
         C : constant Cursor := Prefix (E, Caseless (F), I - 1);
       begin
         not C.Error
         and then C.Offset < E'Length
         and then (declare
                     T : constant Token := Scan (E, Caseless (F), C).Item;
                   begin
                     Codec.Valid (T)
                     and then C.Used + Cost (T.Head) <= Limit
                     and then Codec.Encoded (Code, C.Used, T)));
   pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Present);

   procedure Reveal
     (Code : Tape; E : String; F : Regexp_Flags; I : Positive; Limit : Address)
   with
     Ghost => Static,
     Pre   => Present (Code, E, F, I, Limit),
     Post  =>
       (declare
          C : constant Cursor := Prefix (E, Caseless (F), I - 1);
        begin
          not C.Error
          and then C.Offset < E'Length
          and then (declare
                      T : constant Token := Scan (E, Caseless (F), C).Item;
                    begin
                      Codec.Valid (T)
                      and then C.Used + Cost (T.Head) <= Limit
                      and then Codec.Encoded (Code, C.Used, T)))
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Present);
   begin
      null;
   end Reveal;

   procedure Lemma_Token
     (P : Pattern_Matcher; E : String; F : Regexp_Flags; I : Positive)
   is
      C : constant Cursor := Prefix (E, Caseless (F), I - 1);
   begin
      Reveal (P.Code, E, F, I, P.Used);
      Codec.Round_Trip (P.Code, C.Used, Scan (E, Caseless (F), C).Item);
   end Lemma_Token;

   function Same (L, R : Token) return Boolean
   is (L.Head = R.Head and Pattern_Bytes.Identical (L.Bytes, R.Bytes))
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   procedure Record_Item
     (Code  : Tape;
      E     : String;
      F     : Regexp_Flags;
      I     : Positive;
      C     : Cursor;
      T     : Token;
      Limit : Address)
   with
     Ghost => Static,
     Pre   =>
       not C.Error
       and then C.Offset < E'Length
       and then C = Prefix (E, Caseless (F), I - 1)
       and then Same (T, Scan (E, Caseless (F), C).Item)
       and then Codec.Valid (T)
       and then C.Used + Cost (T.Head) <= Limit
       and then Codec.Encoded (Code, C.Used, T),
     Post  => Present (Code, E, F, I, Limit)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Present);
   begin
      null;
   end Record_Item;

   --  Writing a new instruction cannot affect any earlier instruction.
   procedure Append
     (Before, After : Tape;
      E             : String;
      F             : Regexp_Flags;
      C             : Cursor;
      T             : Token;
      Limit         : Address)
   with
     Ghost => Static,
     Pre   =>
       Before'First = 1
       and then After'First = 1
       and then Integer (Before'Last) >= C.Used
       and then Integer (After'Last) >= Limit
       and then not C.Error
       and then C.Offset < E'Length
       and then C = Prefix (E, Caseless (F), C.Steps)
       and then Same (T, Scan (E, Caseless (F), C).Item)
       and then Codec.Valid (T)
       and then C.Used + Cost (T.Head) = Limit
       and then Codec.Encoded (After, C.Used, T)
       and then (for all J in 1 .. Program_Size (C.Used) =>
                   After (J) = Before (J))
       and then (for all I in 1 .. C.Steps =>
                   Present (Before, E, F, I, C.Used)),
     Post  =>
       (for all I in 1 .. C.Steps + 1 => Present (After, E, F, I, Limit))
   is
   begin
      for I in 1 .. C.Steps loop
         pragma
           Loop_Invariant
             (for all J in 1 .. I - 1 => Present (After, E, F, J, Limit));
         declare
            L : constant Cursor := Prefix (E, Caseless (F), I - 1);
         begin
            Reveal (Before, E, F, I, C.Used);
            Codec.Preserve
              (Before, After, L.Used, C.Used, Scan (E, Caseless (F), L).Item);
            Record_Item
              (After, E, F, I, L, Scan (E, Caseless (F), L).Item, Limit);
         end;
      end loop;
      Record_Item (After, E, F, C.Steps + 1, C, T, Limit);
   end Append;

   procedure Stopped (E : String; F : Regexp_Flags; C : Cursor)
   with
     Ghost => Static,
     Pre   =>
       C.Steps <= E'Length
       and then C = Prefix (E, Caseless (F), C.Steps)
       and then (C.Error or C.Offset = E'Length),
     Post  => C = Final (E, F)
   is
   begin
      for I in C.Steps .. E'Length loop
         pragma Loop_Invariant (Prefix (E, Caseless (F), I) = C);
      end loop;
   end Stopped;

   function Build
     (E : String; F : Regexp_Flags; Capacity : Program_Size)
      return Pattern_Matcher
   is
      C : Cursor := Start;
   begin
      return P : Pattern_Matcher (Capacity) do
         while C.Offset < E'Length and then not C.Error loop
            pragma Loop_Variant (Increases => C.Offset);
            pragma
              Loop_Invariant (C.Depth <= C.Offset and C.Steps <= C.Offset);
            pragma
              Loop_Invariant (Static => C = Prefix (E, Caseless (F), C.Steps));
            pragma
              Loop_Invariant
                (Static =>
                   (for all J in C.Used + 1 .. Natural (Capacity) =>
                      Codec.Read (P.Code, J) = 0));
            pragma
              Loop_Invariant
                (Static =>
                   (if C.Used <= Natural (Capacity)
                    then
                      (for all I in 1 .. C.Steps =>
                         Present (P.Code, E, F, I, C.Used))));
            if Simple (E, C) then
               if C.Used < Natural (Capacity) then
                  declare
                     Before : constant Tape := P.Code
                     with Ghost => Static;
                     T      : constant Token := Scan (E, Caseless (F), C).Item
                     with Ghost => Static;
                  begin
                     P.Code (Program_Size (C.Used + 1)) :=
                       Character'Pos
                         (Pattern_Bytes.Fold
                            (Pattern_Bytes.Byte (E, C.Offset), Caseless (F)));
                     Codec.Witness_Literal (P.Code, C.Used, T);
                     Append (Before, P.Code, E, F, C, T, C.Used + 1);
                  end;
               end if;
               pragma
                 Assert
                   (Static =>
                      Direct (C) = Prefix (E, Caseless (F), C.Steps + 1));
               C := Direct (C);
            else
               declare
                  L : constant Lexeme := Scan (E, Caseless (F), C);
               begin
                  if not L.Tail.Error
                    and then L.Tail.Used <= Natural (Capacity)
                  then
                     declare
                        Before : constant Tape := P.Code
                        with Ghost => Static;
                     begin
                        Codec.Put (P.Code, C.Used, L.Item);
                        Append (Before, P.Code, E, F, C, L.Item, L.Tail.Used);
                     end;
                  end if;
                  pragma
                    Assert
                      (Static =>
                         L.Tail = Prefix (E, Caseless (F), C.Steps + 1));
                  C := L.Tail;
               end;
            end if;
         end loop;
         Stopped (E, F, C);
         P.Valid := Complete (C);
         P.Flags := F;
         P.Count := C.Count;
         P.Alternation := C.Alternation;
         P.Used := C.Used;
         P.Peak := C.Peak;
      end return;
   end Build;

   --  Locate the J'th byte in the first N tokens, or supply zero
   --  beyond them. Offsets come only from the source prefix equations.
   function Byte_At
     (E : String; F : Regexp_Flags; N : Natural; J : Positive) return Octet
   is (if N = 0
       then 0
       else
         (declare
            C : constant Cursor := Prefix (E, Caseless (F), N - 1);
          begin
            (if J <= C.Used
             then Byte_At (E, F, N - 1, J)
             elsif C.Error or C.Offset >= E'Length
             then 0
             else
               (declare
                  T : constant Token := Scan (E, Caseless (F), C).Item;
                begin
                  (if J - C.Used <= Cost (T.Head)
                   then Codec.Field (T, J - C.Used)
                   else 0)))))
   with Ghost => Static, Subprogram_Variant => (Decreases => N);

   function Image
     (E : String; F : Regexp_Flags; C : Cursor; Size : Program_Size)
      return Tape
   is ([for J in 1 .. Size =>
          (if Natural (J) <= C.Used
           then Byte_At (E, F, C.Steps, Natural (J))
           else 0)])
   with Ghost => Static;

   function Script (E : String; F : Regexp_Flags) return Pattern_Matcher
   is (declare
         C    : constant Cursor := Final (E, F);
         Size : constant Program_Size := Program_Size (Required (C));
       begin
         (Size,
          F,
          C.Count,
          Complete (C),
          C.Alternation,
          C.Used,
          C.Peak,
          Image (E, F, C, Size)));

   procedure At_Byte
     (P : Pattern_Matcher;
      E : String;
      F : Regexp_Flags;
      N : Natural;
      J : Positive)
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => N),
     Pre                =>
       Enabled (P)
       and then Compiled (P, E, F)
       and then N <= Final (E, F).Steps
       and then J <= Prefix (E, Caseless (F), N).Used,
     Post               => Codec.Read (P.Code, J) = Byte_At (E, F, N, J)
   is
   begin
      pragma Assert (N > 0);
      declare
         C : constant Cursor := Prefix (E, Caseless (F), N - 1);
         D : constant Cursor := Prefix (E, Caseless (F), N);
      begin
         if J <= C.Used then
            At_Byte (P, E, F, N - 1, J);
         else
            Reveal (P.Code, E, F, N, P.Used);
            if N < Final (E, F).Steps then
               Reveal (P.Code, E, F, N + 1, P.Used);
            end if;
            pragma Assert (not D.Error);
            pragma
              Assert
                (D.Used = C.Used + Cost (Scan (E, Caseless (F), C).Item.Head));
            Codec.Lemma_Field
              (P.Code, C.Used, Scan (E, Caseless (F), C).Item, J - C.Used);
         end if;
      end;
   end At_Byte;

   procedure Lemma_Script (P : Pattern_Matcher; E : String; F : Regexp_Flags)
   is
      R : constant Pattern_Matcher := Script (E, F);
   begin
      for J in 1 .. P.Used loop
         At_Byte (P, E, F, Final (E, F).Steps, J);
         pragma
           Assert
             (Codec.Read (R.Code, J) = Byte_At (E, F, Final (E, F).Steps, J));
         pragma
           Loop_Invariant
             (for all I in 1 .. J =>
                Codec.Read (R.Code, I) = Codec.Read (P.Code, I));
      end loop;
      pragma
        Assert
          (for all J in P.Used + 1 .. Positive'Last =>
             Codec.Read (P.Code, J) = 0 and Codec.Read (R.Code, J) = 0);
   end Lemma_Script;

   function Same_Tape (L, R : Tape) return Boolean
   is (L'First = R'First and L'Last = R'Last and L = R)
   with Ghost => Static, Annotate => (GNATprove, Logical_Equal);

   procedure Equal_Prefix (L, R : Tape)
   with
     Ghost => Static,
     Pre   =>
       L'First = 1
       and then R'First = 1
       and then R'Last in 1 .. L'Last
       and then (for all J in 1 .. Natural (R'Last) =>
                   Codec.Read (L, J) = Codec.Read (R, J)),
     Post  => Same_Tape (L (R'Range), R)
   is
   begin
      for J in R'Range loop
         pragma
           Assert (Codec.Read (L, Integer (J)) = Codec.Read (R, Integer (J)));
         pragma Loop_Invariant (for all K in R'First .. J => L (K) = R (K));
      end loop;
      pragma Assert (L (R'Range) = R);
   end Equal_Prefix;

   function Identical (L, R : Pattern_Matcher) return Boolean
   is (L.Size = R.Size
       and L.Flags = R.Flags
       and L.Count = R.Count
       and L.Valid = R.Valid
       and L.Alternation = R.Alternation
       and L.Used = R.Used
       and L.Peak = R.Peak
       and Same_Tape (L.Code, R.Code));

   --  Most expressions fit in a small local buffer. A larger one still
   --  gets its exact size on this pass, then takes the ordinary two-pass
   --  route. A caller supplying a capacity always compiles just once.
   function Prepare
     (E : String; F : Regexp_Flags; Capacity : Program_Size := Auto_Size)
      return Pattern_Matcher
   is
      Local_Size : constant Program_Size := 128;
   begin
      if Capacity /= Auto_Size then
         return Build (E, F, Capacity);
      end if;
      declare
         Temp : constant Pattern_Matcher := Build (E, F, Local_Size);
         Size : constant Program_Size :=
           Program_Size (Positive'Max (1, Temp.Used));
      begin
         if not Enabled (Temp) or else Temp.Used = 0 then
            return Build (E, F, Size);
         end if;
         declare
            Q : constant Pattern_Matcher := Build (E, F, Size)
            with Ghost => Static;
         begin
            Lemma_Script (Temp, E, F);
            Lemma_Script (Q, E, F);
            Equal_Prefix (Temp.Code, Q.Code);
         end;
         return
           (Size,
            F,
            Temp.Count,
            Temp.Valid,
            Temp.Alternation,
            Temp.Used,
            Temp.Peak,
            Temp.Code (1 .. Size));
      end;
   end Prepare;
end Spark_Regpat.Compiler;
