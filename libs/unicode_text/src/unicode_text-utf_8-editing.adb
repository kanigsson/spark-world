package body Unicode_Text.UTF_8.Editing
  with SPARK_Mode
is
   --  Half-open byte interval, including the empty interval after the last
   --  possible Ada array index.
   function Part (S : String; Low, High : Natural) return String
   is (if Low = High then "" else S (S'First + Low .. S'First + (High - 1)))
   with Ghost => Static, Pre => Low <= High and then High <= S'Length;

   procedure Advance (S : String; C : in out Cursor_Type; Count : Natural)
   with
     Pre  =>
       (Static =>
          Is_Valid_UTF_8 (S)
          and then Is_Valid_Cursor (S, C)
          and then Byte_Offset (C) <= S'Length
          and then Big_Model_Index (C) - 1 + To_Big_Integer (Count)
                   <= Scalar_Sequences.Length (Model (S))),
     Post =>
       (Static =>
          Is_Valid_Cursor (S, C)
          and then Byte_Offset (C) in Byte_Offset (C'Old) .. S'Length
          and then Big_Model_Index (C)
                   = Big_Model_Index (C'Old) + To_Big_Integer (Count)
          and then Is_Valid_UTF_8
                     (Part (S, Byte_Offset (C'Old), Byte_Offset (C)))
          and then Is_Slice
                     (Model (S),
                      Big_Model_Index (C'Old),
                      To_Big_Integer (Count),
                      Model (Part (S, Byte_Offset (C'Old), Byte_Offset (C)))))
   is
      Low   : constant Natural := Byte_Offset (C)
      with Ghost => Static;
      Start : constant Big_Positive := Big_Model_Index (C)
      with Ghost => Static;
      Value : Scalar_Value;
   begin
      for I in 1 .. Count loop
         pragma
           Loop_Invariant
             (Static =>
                Is_Valid_Cursor (S, C)
                and then Byte_Offset (C) in Low .. S'Length
                and then Big_Model_Index (C) = Start + To_Big_Integer (I - 1)
                and then Is_Valid_UTF_8 (Part (S, Low, Byte_Offset (C)))
                and then Is_Slice
                           (Model (S),
                            Start,
                            To_Big_Integer (I - 1),
                            Model (Part (S, Low, Byte_Offset (C)))));
         declare
            Old_End : constant Natural := Byte_Offset (C)
            with Ghost => Static;
         begin
            pragma Assert (Static => Has_Element (S, C));
            Lemma_Decode_Encode_At (S, Old_End);
            SPARK_UTF_8.Next (S, C, Value);
            SPARK_UTF_8.Lemma_Append
              (Part (S, Low, Old_End), Value, Part (S, Low, Byte_Offset (C)));
            Lemma_Extend_Slice
              (Model (S),
               Start,
               To_Big_Integer (I - 1),
               Model (Part (S, Low, Old_End)),
               Value,
               Model (Part (S, Low, Byte_Offset (C))));
         end;
      end loop;
   end Advance;

   procedure Prove_Tail (S : String; C : Cursor_Type; Remaining : Natural)
   with
     Ghost => Static,
     Pre   =>
       Is_Valid_UTF_8 (S)
       and then Is_Valid_Cursor (S, C)
       and then Byte_Offset (C) <= S'Length
       and then Big_Model_Index (C) - 1 + To_Big_Integer (Remaining)
                = Scalar_Sequences.Length (Model (S)),
     Post  =>
       Is_Valid_UTF_8 (Part (S, Byte_Offset (C), S'Length))
       and then Is_Slice
                  (Model (S),
                   Big_Model_Index (C),
                   To_Big_Integer (Remaining),
                   Model (Part (S, Byte_Offset (C), S'Length)))
   is
      Tail : Cursor_Type := C;
   begin
      Advance (S, Tail, Remaining);
      pragma Assert (not Has_Element (S, Tail));
   end Prove_Tail;

   function Locate
     (S : String; First : Positive; Count : Natural) return Byte_Span
   with
     Pre  => Has_Slice (S, First, Count),
     Post =>
       (Static =>
          Locate'Result.First <= Locate'Result.Past_Last
          and then Locate'Result.Past_Last <= S'Length
          and then Is_Valid_UTF_8 (Part (S, 0, Locate'Result.First))
          and then Is_Slice
                     (Model (S),
                      1,
                      To_Big_Integer (First - 1),
                      Model (Part (S, 0, Locate'Result.First)))
          and then Is_Valid_UTF_8 (Part (S, Locate'Result.Past_Last, S'Length))
          and then Is_Slice
                     (Model (S),
                      To_Big_Integer (First) + To_Big_Integer (Count),
                      To_Big_Integer
                        (Code_Point_Length (S) - (First - 1) - Count),
                      Model (Part (S, Locate'Result.Past_Last, S'Length)))
          and then Locate'Result.Past_Last - Locate'Result.First
                   = Slice (S, First, Count)'Length)
   is
      C   : Cursor_Type := UTF_8.First (S);
      Low : Natural;
   begin
      Advance (S, C, First - 1);
      Low := Byte_Offset (C);
      Advance (S, C, Count);
      declare
         Removed  : constant String := Part (S, Low, Byte_Offset (C))
         with Ghost => Static;
         Selected : constant String := Slice (S, First, Count)
         with Ghost => Static;
      begin
         Lemma_Encoding_Injective (Removed, Selected, Model (Removed));
         Prove_Tail (S, C, Code_Point_Length (S) - (First - 1) - Count);
      end;
      return (Low, Byte_Offset (C));
   end Locate;

   function Byte_Count
     (S : String; First : Positive; Count : Natural) return Natural
   is
      Span : constant Byte_Span := Locate (S, First, Count);
   begin
      return Span.Past_Last - Span.First;
   end Byte_Count;

   procedure Lemma_Equal_Byte_Count
     (Left, Right : String; First : Positive; Count : Natural)
   is
      L : constant String := Slice (Left, First, Count);
      R : constant String := Slice (Right, First, Count);
   begin
      Lemma_Encoding_Injective (L, R, Model (L));
   end Lemma_Equal_Byte_Count;

   procedure Replace_Slice
     (Buffer : in out String;
      Used   : in out Natural;
      First  : Positive;
      Count  : Natural;
      Item   : String)
   is
      Span       : constant Byte_Span :=
        Locate
          (Buffer (Buffer'First .. (Buffer'First - 1) + Used), First, Count);
      Tail       : constant Natural := Used - Span.Past_Last;
      Middle_End : constant Natural := Span.First + Item'Length;
      Before     : constant String := Part (Buffer, 0, Span.First)
      with Ghost => Static;
      After      : constant String := Part (Buffer, Span.Past_Last, Used)
      with Ghost => Static;
   begin
      if Tail > 0 and then Middle_End /= Span.Past_Last then
         Buffer
           (Buffer'First
            + Middle_End
            .. (Buffer'First - 1) + Middle_End + Tail) :=
           Buffer (Buffer'First + Span.Past_Last .. (Buffer'First - 1) + Used);
      end if;
      if Item'Length > 0 then
         Buffer
           (Buffer'First + Span.First .. (Buffer'First - 1) + Middle_End) :=
           Item;
      end if;
      Used := Middle_End + Tail;
      Lemma_Concatenation (Before, Item, Part (Buffer, 0, Middle_End));
      Lemma_Concatenation
        (Part (Buffer, 0, Middle_End), After, Prefix_Bytes (Buffer, Used));
   end Replace_Slice;
end Unicode_Text.UTF_8.Editing;
