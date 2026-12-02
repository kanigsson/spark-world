package body Unicode_Text.UTF_8
  with SPARK_Mode
is
   use type Scalar_Sequences.Sequence;

   procedure Append
     (Buffer : in out String; Used : in out Natural; Value : Scalar_Value)
   is
      Before  : constant String := Prefix_Bytes (Buffer, Used)
      with Ghost => Static;
      Encoded : constant String := Encode_One (Value);
      Start   : constant Positive := Buffer'First + Used;
   begin
      Buffer (Start .. Start + (Encoded'Length - 1)) := Encoded;
      Used := Used + Encoded'Length;
      Lemma_Concatenation (Before, Encoded, Prefix_Bytes (Buffer, Used));
   end Append;

   --  A split may return an empty span at the end even when the one-past
   --  scalar index exceeds Positive'Last. Handle that span directly.
   function Code_Point_Length (S : String; Span : Byte_Span) return Natural
   is (if Span.First = S'Length
       then 0
       else SPARK_UTF_8.Code_Point_Length (S, Span));

   function Model (S : String; Span : Byte_Span) return Text
   is (if Span.First = S'Length
       then Scalar_Sequences.Empty_Sequence
       else SPARK_UTF_8.Model (S, Span));

   function Slice (S : String; Span : Byte_Span) return String
   is (if Span.First = S'Length then "" else SPARK_UTF_8.Slice (S, Span));

   function To_Byte_Span
     (S : String; First : Positive; Count : Natural) return Byte_Span
   is
      Span : constant Byte_Span := SPARK_UTF_8.To_Byte_Span (S, First, Count);
   begin
      if Span.First = S'Length then
         pragma Assert (Static => SPARK_UTF_8.Slice (S, Span) = "");
      end if;
      return Span;
   end To_Byte_Span;

   function Find
     (Haystack : String; Needle : String; From : Positive := 1) return Natural
   with
     Refined_Post =>
       (Static =>
          Is_First_Occurrence
            (Haystack => Model (Haystack),
             Needle   => Model (Needle),
             From     => To_Big_Integer (From),
             Result   => To_Big_Integer (Find'Result)))
   is
      Haystack_Length : constant Natural := Code_Point_Length (Haystack);
      Needle_Length   : constant Natural := Code_Point_Length (Needle);

      function Matches_At_Position (First : Positive) return Boolean
      with
        Pre  =>
          Is_Valid_UTF_8 (Haystack)
          and then Is_Valid_UTF_8 (Needle)
          and then First - 1 <= Haystack_Length,
        Post =>
          (Static =>
             Matches_At_Position'Result
             = Matches_At
                 (Model (Haystack), Model (Needle), To_Big_Integer (First)))
      is
      begin
         if Needle_Length > Haystack_Length - (First - 1) then
            return False;
         end if;

         for Offset in 1 .. Needle_Length loop
            pragma Loop_Invariant (First - 1 + Offset <= Haystack_Length);
            pragma
              Loop_Invariant
                (Static =>
                   (for all I in Model (Needle) =>
                      (if I < To_Big_Integer (Offset)
                       then
                         Scalar_Sequences.Get (Model (Needle), I)
                         = Scalar_Sequences.Get
                             (Model (Haystack),
                              To_Big_Integer (First) + I - 1))));

            if Element (Needle, Offset)
              /= Element (Haystack, First - 1 + Offset)
            then
               return False;
            end if;
         end loop;
         return True;
      end Matches_At_Position;
   begin
      if Needle_Length = 0 then
         return From;
      elsif Needle_Length > Haystack_Length - (From - 1) then
         return 0;
      end if;

      for Candidate in From .. Haystack_Length - Needle_Length + 1 loop
         pragma
           Loop_Invariant
             (Static =>
                (for all I in Model (Haystack) =>
                   (if I >= To_Big_Integer (From)
                      and then I < To_Big_Integer (Candidate)
                    then
                      not Matches_At (Model (Haystack), Model (Needle), I))));

         if Matches_At_Position (Candidate) then
            return Candidate;
         end if;
      end loop;
      return 0;
   end Find;

   function Find
     (S : String; Value : Scalar_Value; From : Positive := 1) return Natural
   is
      Cursor  : Cursor_Type := First (S);
      Visited : Natural := 0;
      Current : Scalar_Value;
   begin
      while Has_Element (S, Cursor) loop
         pragma
           Loop_Invariant
             (Static =>
                Is_Valid_Cursor (S, Cursor)
                and then Big_Model_Index (Cursor)
                         = To_Big_Integer (Visited) + 1);
         pragma
           Loop_Invariant
             (Static =>
                (for all I in Model (S) =>
                   (if I >= To_Big_Integer (From)
                      and then I <= To_Big_Integer (Visited)
                    then Scalar_Sequences.Get (Model (S), I) /= Value)));
         pragma Loop_Variant (Increases => Visited);
         SPARK_UTF_8.Next (S, Cursor, Current);
         Visited := Visited + 1;
         if Visited >= From and then Current = Value then
            return Visited;
         end if;
      end loop;
      return 0;
   end Find;

   function Reverse_Find (S : String; Value : Scalar_Value) return Natural is
      Cursor  : Cursor_Type := First (S);
      Visited : Natural := 0;
      Current : Scalar_Value;
      Last    : Natural := 0;
   begin
      while Has_Element (S, Cursor) loop
         pragma Loop_Invariant (Last <= Visited);
         pragma
           Loop_Invariant
             (Static =>
                Is_Valid_Cursor (S, Cursor)
                and then Big_Model_Index (Cursor)
                         = To_Big_Integer (Visited) + 1);
         pragma
           Loop_Invariant
             (Static =>
                (if Last > 0
                 then
                   Scalar_Sequences.Get (Model (S), To_Big_Integer (Last))
                   = Value));
         pragma
           Loop_Invariant
             (Static =>
                (for all I in Model (S) =>
                   (if I > To_Big_Integer (Last)
                      and then I <= To_Big_Integer (Visited)
                    then Scalar_Sequences.Get (Model (S), I) /= Value)));
         pragma Loop_Variant (Increases => Visited);
         SPARK_UTF_8.Next (S, Cursor, Current);
         Visited := Visited + 1;
         if Current = Value then
            Last := Visited;
         end if;
      end loop;
      return Last;
   end Reverse_Find;

   function Contains (Haystack : String; Needle : String) return Boolean is
      Result : constant Natural := Find (Haystack, Needle);
   begin
      return Result /= 0;
   end Contains;

   function Start_Split return Split_State
   is (Index => 1, Done => False);

   procedure Next
     (Source    : String;
      Separator : String;
      State     : in out Split_State;
      Segment   : out Byte_Span;
      Has_Value : out Boolean)
   is
      Source_Length    : constant Natural := Code_Point_Length (Source);
      Separator_Length : constant Natural := Code_Point_Length (Separator);
   begin
      if State.Done then
         Segment := (First => 0, Past_Last => 0);
         Has_Value := False;
         return;
      end if;

      Has_Value := True;

      if Source_Length = 0 or else State.Index > Cursor_Index (Source_Length)
      then
         pragma
           Assert
             (Static =>
                Big_Split_Model_Index (State)
                = To_Big_Integer (Source_Length) + 1);
         Segment := (First => Source'Length, Past_Last => Source'Length);
         State.Done := True;
         return;
      end if;

      pragma Assert (State.Index <= Cursor_Index (Positive'Last));
      declare
         From  : constant Positive := Positive (State.Index);
         Found : constant Natural := Find (Source, Separator, From);
      begin
         if Found = 0 then
            Segment :=
              To_Byte_Span
                (Source, First => From, Count => Source_Length - (From - 1));
            State.Index := Cursor_Index (Source_Length) + 1;
            State.Done := True;
         else
            pragma Assert (Found >= From);
            pragma Assert (Found - 1 + Separator_Length <= Source_Length);
            Segment :=
              To_Byte_Span (Source, First => From, Count => Found - From);
            State.Index :=
              Cursor_Index (Found) + Cursor_Index (Separator_Length);
         end if;
      end;
   end Next;

   procedure Next
     (Source    : String;
      Separator : Scalar_Value;
      State     : in out Split_State;
      Segment   : out Byte_Span;
      Has_Value : out Boolean)
   is
      Source_Length : constant Natural := Code_Point_Length (Source);
   begin
      if State.Done then
         Segment := (First => 0, Past_Last => 0);
         Has_Value := False;
         return;
      end if;

      Has_Value := True;

      if Source_Length = 0 or else State.Index > Cursor_Index (Source_Length)
      then
         pragma
           Assert
             (Static =>
                Big_Split_Model_Index (State)
                = To_Big_Integer (Source_Length) + 1);
         Segment := (First => Source'Length, Past_Last => Source'Length);
         State.Done := True;
         return;
      end if;

      pragma Assert (State.Index <= Cursor_Index (Positive'Last));
      declare
         From  : constant Positive := Positive (State.Index);
         Found : constant Natural := Find (Source, Separator, From);
      begin
         if Found = 0 then
            Segment :=
              To_Byte_Span
                (Source, First => From, Count => Source_Length - (From - 1));
            State.Index := Cursor_Index (Source_Length) + 1;
            State.Done := True;
         else
            pragma Assert (Found >= From);
            Segment :=
              To_Byte_Span (Source, First => From, Count => Found - From);
            State.Index := Cursor_Index (Found) + 1;
         end if;
      end;
   end Next;

   procedure Lemma_Decode_Encode_At (S : String; Offset : Natural) is
      Unit    : constant Decoded_Unit := Decode_One (S, Offset)
      with Ghost => Static;
      Encoded : constant String := Encode_One (Unit.Value)
      with Ghost => Static;
   begin
      case Unit.Width is
         when 1 =>
            pragma Assert (Static => Unit.Value <= 16#7F#);
            pragma Assert (Static => Unit.Width = Encoding_Width (Unit.Value));
            pragma
              Assert (Static => Octet_At (S, Offset) = Octet_At (Encoded, 0));
            pragma Assert (Static => S (S'First + Offset) = Encoded (1));

         when 2 =>
            pragma Assert (Static => Unit.Value in 16#80# .. 16#7FF#);
            pragma Assert (Static => Unit.Width = Encoding_Width (Unit.Value));
            pragma
              Assert (Static => Octet_At (S, Offset) = Octet_At (Encoded, 0));
            pragma
              Assert
                (Static => Octet_At (S, Offset + 1) = Octet_At (Encoded, 1));
            pragma Assert (Static => S (S'First + Offset) = Encoded (1));
            pragma Assert (Static => S (S'First + Offset + 1) = Encoded (2));

         when 3 =>
            pragma
              Assert
                (Static =>
                   Unit.Value in 16#800# .. 16#D7FF# | 16#E000# .. 16#FFFF#);
            pragma Assert (Static => Unit.Width = Encoding_Width (Unit.Value));
            pragma
              Assert (Static => Octet_At (S, Offset) = Octet_At (Encoded, 0));
            pragma
              Assert
                (Static => Octet_At (S, Offset + 1) = Octet_At (Encoded, 1));
            pragma
              Assert
                (Static => Octet_At (S, Offset + 2) = Octet_At (Encoded, 2));
            pragma Assert (Static => S (S'First + Offset) = Encoded (1));
            pragma Assert (Static => S (S'First + Offset + 1) = Encoded (2));
            pragma Assert (Static => S (S'First + Offset + 2) = Encoded (3));

         when 4 =>
            pragma Assert (Static => Unit.Value in 16#1_0000# .. 16#10_FFFF#);
            pragma Assert (Static => Unit.Width = Encoding_Width (Unit.Value));
            pragma
              Assert (Static => Octet_At (S, Offset) = Octet_At (Encoded, 0));
            pragma
              Assert
                (Static => Octet_At (S, Offset + 1) = Octet_At (Encoded, 1));
            pragma
              Assert
                (Static => Octet_At (S, Offset + 2) = Octet_At (Encoded, 2));
            pragma
              Assert
                (Static => Octet_At (S, Offset + 3) = Octet_At (Encoded, 3));
            pragma Assert (Static => S (S'First + Offset) = Encoded (1));
            pragma Assert (Static => S (S'First + Offset + 1) = Encoded (2));
            pragma Assert (Static => S (S'First + Offset + 2) = Encoded (3));
            pragma Assert (Static => S (S'First + Offset + 3) = Encoded (4));
      end case;
   end Lemma_Decode_Encode_At;

   procedure Lemma_Same_Bytes_Reflexive (S : String; Offset, Count : Natural)
   is null;

   procedure Lemma_Same_Bytes_At
     (Left         : String;
      Left_Offset  : Natural;
      Right        : String;
      Right_Offset : Natural;
      Count        : Natural;
      Index        : Natural)
   is null;

   procedure Lemma_Same_Bytes_Suffix
     (Left         : String;
      Left_Offset  : Natural;
      Right        : String;
      Right_Offset : Natural;
      Count        : Natural;
      Dropped      : Natural)
   is null;

   procedure Lemma_Same_Bytes_Concatenation
     (Left         : String;
      Left_Offset  : Natural;
      Right        : String;
      Right_Offset : Natural;
      First_Count  : Natural;
      Second_Count : Natural) is
   begin
      for I in 1 .. First_Count + Second_Count loop
         if I <= First_Count then
            Lemma_Same_Bytes_At
              (Left, Left_Offset, Right, Right_Offset, First_Count, I - 1);
         else
            Lemma_Same_Bytes_At
              (Left,
               Left_Offset + First_Count,
               Right,
               Right_Offset + First_Count,
               Second_Count,
               I - 1 - First_Count);
         end if;
         pragma
           Loop_Invariant
             (Same_Bytes (Left, Left_Offset, Right, Right_Offset, I));
      end loop;
   end Lemma_Same_Bytes_Concatenation;

   procedure Lemma_Same_Bytes_Prefixes (Left, Right : String; Count : Natural)
   is null;

   procedure Lemma_Same_Bytes_Whole_Equality (Left, Right : String) is
   begin
      for I in 1 .. Left'Length loop
         Lemma_Same_Bytes_At (Left, 0, Right, 0, Left'Length, I - 1);
         pragma
           Loop_Invariant
             (Left (Left'First .. Left'First + (I - 1))
                = Right (Right'First .. Right'First + (I - 1)));
      end loop;
   end Lemma_Same_Bytes_Whole_Equality;

   procedure Lemma_ASCII_Valid (S : String) is
      Check : constant Validation_Result := Validate (S);
   begin
      pragma Assert (Check.Valid);
      declare
         Cursor : Cursor_Type := First (S);
         Value  : Scalar_Value;
      begin
         while Has_Element (S, Cursor) loop
            pragma Loop_Invariant (Is_Valid_Cursor (S, Cursor));
            pragma
              Loop_Invariant
                (Big_Model_Index (Cursor)
                   = To_Big_Integer (Byte_Offset (Cursor)) + 1);
            pragma Loop_Invariant (Byte_Offset (Cursor) <= S'Length);
            pragma Loop_Variant (Decreases => S'Length - Byte_Offset (Cursor));
            SPARK_UTF_8.Next (S, Cursor, Value);
         end loop;
      end;
   end Lemma_ASCII_Valid;

   procedure Lemma_Encoding_Injective (Left, Right : String; Value : Text) is
      Left_Cursor             : Cursor_Type := First (Left);
      Right_Cursor            : Cursor_Type := First (Right);
      Left_Value, Right_Value : Scalar_Value;
   begin
      while Has_Element (Left, Left_Cursor) loop
         pragma Loop_Invariant (Is_Valid_Cursor (Left, Left_Cursor));
         pragma Loop_Invariant (Is_Valid_Cursor (Right, Right_Cursor));
         pragma
           Loop_Invariant
             (Big_Model_Index (Left_Cursor) = Big_Model_Index (Right_Cursor));
         pragma
           Loop_Invariant
             (Byte_Offset (Left_Cursor) = Byte_Offset (Right_Cursor));
         pragma Loop_Invariant (Byte_Offset (Left_Cursor) <= Left'Length);
         pragma Loop_Invariant (Byte_Offset (Right_Cursor) <= Right'Length);
         pragma
           Loop_Invariant
             (Same_Bytes (Left, 0, Right, 0, Byte_Offset (Left_Cursor)));
         pragma
           Loop_Variant (Decreases => Left'Length - Byte_Offset (Left_Cursor));
         pragma Assert (Has_Element (Right, Right_Cursor));
         declare
            Offset : constant Natural := Byte_Offset (Left_Cursor);
         begin
            Lemma_Decode_Encode_At (Left, Offset);
            Lemma_Decode_Encode_At (Right, Offset);
            SPARK_UTF_8.Next (Left, Left_Cursor, Left_Value);
            SPARK_UTF_8.Next (Right, Right_Cursor, Right_Value);
            pragma Assert (Left_Value = Right_Value);
            pragma
              Assert
                (Same_Bytes
                   (Left,
                    Offset,
                    Right,
                    Offset,
                    Natural (Encoding_Width (Left_Value))));
            Lemma_Same_Bytes_Concatenation
              (Left,
               0,
               Right,
               0,
               Offset,
               Natural (Encoding_Width (Left_Value)));
         end;
      end loop;
      pragma Assert (not Has_Element (Right, Right_Cursor));
   end Lemma_Encoding_Injective;

   --  Rebuild the destination prefix one encoded scalar at a time. This
   --  works even if Source and Result have different Ada array bounds.
   procedure Lemma_Copy_Append (Source, Result : String; Start : Natural)
   with
     Ghost => Static,
     Pre   =>
       Start <= Result'Length
       and then Source'Length <= Result'Length - Start
       and then Is_Valid_UTF_8 (Source)
       and then Is_Valid_UTF_8 (Prefix_Bytes (Result, Start))
       and then Same_Bytes (Source, 0, Result, Start, Source'Length),
     Post  =>
       Is_Valid_UTF_8 (Prefix_Bytes (Result, Start + Source'Length))
       and then Is_Concatenation
                  (Model (Prefix_Bytes (Result, Start)),
                   Model (Source),
                   Model (Prefix_Bytes (Result, Start + Source'Length)))
   is
      Cursor  : Cursor_Type := First (Source);
      Value   : Scalar_Value;
      Initial : constant Text := Model (Prefix_Bytes (Result, Start));

      function Prefix (Offset : Natural) return String
      is (Prefix_Bytes (Result, Start + Offset))
      with
        Pre => Start <= Result'Length and then Offset <= Result'Length - Start;
   begin
      while Has_Element (Source, Cursor) loop
         pragma Loop_Invariant (Is_Valid_Cursor (Source, Cursor));
         pragma Loop_Invariant (Byte_Offset (Cursor) <= Source'Length);
         pragma
           Loop_Invariant (Is_Valid_UTF_8 (Prefix (Byte_Offset (Cursor))));
         pragma
           Loop_Invariant
             (Scalar_Sequences.Length (Model (Prefix (Byte_Offset (Cursor))))
                = Scalar_Sequences.Length (Initial)
                  + Big_Model_Index (Cursor)
                  - 1);
         pragma
           Loop_Invariant
             (for all I in Model (Source) =>
                (if I < Big_Model_Index (Cursor)
                 then
                   Scalar_Sequences.Get (Model (Source), I)
                   = Scalar_Sequences.Get
                       (Model (Prefix (Byte_Offset (Cursor))),
                        Scalar_Sequences.Length (Initial) + I)));
         pragma
           Loop_Invariant
             (Unicode_Text.Models.Is_Prefix
                (Initial, Model (Prefix (Byte_Offset (Cursor)))));
         pragma
           Loop_Variant (Decreases => Source'Length - Byte_Offset (Cursor));
         declare
            Offset : constant Natural := Byte_Offset (Cursor);
         begin
            Lemma_Decode_Encode_At (Source, Offset);
            SPARK_UTF_8.Next (Source, Cursor, Value);
            SPARK_UTF_8.Lemma_Append
              (Prefix (Offset), Value, Prefix (Byte_Offset (Cursor)));
         end;
      end loop;
   end Lemma_Copy_Append;

   procedure Lemma_Equality (Left, Right : String) is
   begin
      if Model (Left) = Model (Right) then
         Lemma_Encoding_Injective (Left, Right, Model (Left));
         Lemma_Same_Bytes_Whole_Equality (Left, Right);
      elsif Left = Right then
         Lemma_Copy_Append (Left, Right, 0);
      end if;
   end Lemma_Equality;

   procedure Lemma_Concatenation (Left, Right, Result : String) is
   begin
      Lemma_Copy_Append (Left, Result, 0);
      Lemma_Copy_Append (Right, Result, Left'Length);
   end Lemma_Concatenation;

   procedure Next
     (S : String; Cursor : in out Cursor_Type; Value : out Scalar_Value) is
   begin
      pragma Assert (Static => Has_Element (S, Cursor));
      SPARK_UTF_8.Next (S, Cursor, Value);
   end Next;

   procedure Lemma_Prefix (Prefix, Whole : String) is null;

   procedure Lemma_Suffix (Suffix, Whole : String) is null;

   procedure Lemma_Comparison (Left, Right : String) is null;

   procedure Lemma_Encoding_Unique (S : String; Left, Right : Text) is null;

   procedure Lemma_Encode_Decode (Value : Scalar_Value) is null;

end Unicode_Text.UTF_8;
