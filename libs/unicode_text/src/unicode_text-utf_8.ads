pragma Ada_2022;

with SPARK.Big_Integers;  use SPARK.Big_Integers;
with SPARK.Strings.Unicode.UTF_8;
with Unicode_Text.Models; use Unicode_Text.Models;

package Unicode_Text.UTF_8
  with SPARK_Mode
is
   use type Scalar_Sequences.Sequence;

   package SPARK_UTF_8 renames SPARK.Strings.Unicode.UTF_8;

   subtype Octet is SPARK_UTF_8.Octet;
   subtype Encoded_Width is SPARK_UTF_8.Encoded_Width;
   subtype Decoded_Unit is SPARK_UTF_8.Decoded_Unit;
   subtype Validation_Result is SPARK_UTF_8.Validation_Result;
   use type Encoded_Width;

   function To_Octet (Value : Character) return Octet
   renames SPARK_UTF_8.To_Octet;

   function Octet_At (S : String; Byte_Offset : Natural) return Octet
   renames SPARK_UTF_8.Octet_At;

   function Encoding_Width (Value : Scalar_Value) return Encoded_Width
   renames SPARK_UTF_8.Encoding_Width;

   function Encode_One (Value : Scalar_Value) return String
   renames SPARK_UTF_8.Encode_One;

   function Sequence_Width_At
     (S : String; Byte_Offset : Natural) return Natural
   renames SPARK_UTF_8.Sequence_Width_At;

   function Valid_At (S : String; Byte_Offset : Natural) return Boolean
   renames SPARK_UTF_8.Valid_At;

   function Decode_One (S : String; Byte_Offset : Natural) return Decoded_Unit
   renames SPARK_UTF_8.Decode_One;

   function Is_Valid_UTF_8 (S : String) return Boolean
   renames SPARK_UTF_8.Is_Valid_UTF_8;

   function Is_ASCII (S : String) return Boolean renames SPARK_UTF_8.Is_ASCII;

   function Byte_Length (S : String) return Natural
   is (S'Length);

   function Model (S : String) return Text renames SPARK_UTF_8.Model;

   function Is_Encoding (S : String; Value : Text) return Boolean
   is (Value = Model (S))
   with Ghost => Static, Pre => Is_Valid_UTF_8 (S);
   --  Relates the complete byte sequence in S to the complete scalar sequence
   --  in Value.  It is independent of Ada array bounds.

   function Same_Bytes
     (Left         : String;
      Left_Offset  : Natural;
      Right        : String;
      Right_Offset : Natural;
      Count        : Natural) return Boolean
   renames SPARK_UTF_8.Same_Bytes;
   --  Positional equality of two byte ranges.  The relation uses zero-based
   --  offsets and is independent of the Ada bounds of either string.

   function Prefix_Bytes (S : String; Count : Natural) return String
   is (if Count = 0 then "" else S (S'First .. S'Last - (S'Length - Count)))
   with Ghost => Static, Pre => Count <= S'Length;

   --  Append to the valid prefix of caller-provided storage. Bytes outside
   --  the encoding, including unused storage, retain their values.
   procedure Append
     (Buffer : in out String; Used : in out Natural; Value : Scalar_Value)
   with
     Global => null,
     Pre    =>
       (Runtime =>
          Used <= Buffer'Length
          and then Natural (Encoding_Width (Value)) <= Buffer'Length - Used,
        Static  => Is_Valid_UTF_8 (Prefix_Bytes (Buffer, Used))),
     Post   =>
       (Runtime => Used = Used'Old + Natural (Encoding_Width (Value)),
        Static  =>
          Is_Valid_UTF_8 (Prefix_Bytes (Buffer, Used))
          and then Is_Append
                     (Model (Prefix_Bytes (Buffer'Old, Used'Old)),
                      Value,
                      Model (Prefix_Bytes (Buffer, Used)))
          and then Same_Bytes (Buffer'Old, 0, Buffer, 0, Used'Old)
          and then Same_Bytes
                     (Encode_One (Value),
                      0,
                      Buffer,
                      Used'Old,
                      Natural (Encoding_Width (Value)))
          and then Same_Bytes
                     (Buffer'Old, Used, Buffer, Used, Buffer'Length - Used));

   function Is_Byte_Concatenation (Left, Right, Result : String) return Boolean
   is (Result'Length = Left'Length + Right'Length
       and then Same_Bytes (Left, 0, Result, 0, Left'Length)
       and then Same_Bytes (Right, 0, Result, Left'Length, Right'Length))
   with Ghost => Static, Pre => Left'Length <= Natural'Last - Right'Length;

   procedure Lemma_Same_Bytes_Reflexive (S : String; Offset, Count : Natural)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Offset <= S'Length and then Count <= S'Length - Offset,
     Post   => Same_Bytes (S, Offset, S, Offset, Count);

   procedure Lemma_Same_Bytes_At
     (Left         : String;
      Left_Offset  : Natural;
      Right        : String;
      Right_Offset : Natural;
      Count        : Natural;
      Index        : Natural)
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Left_Offset <= Left'Length
       and then Count <= Left'Length - Left_Offset
       and then Right_Offset <= Right'Length
       and then Count <= Right'Length - Right_Offset
       and then Same_Bytes (Left, Left_Offset, Right, Right_Offset, Count)
       and then Index < Count,
     Post   =>
       Octet_At (Left, Left_Offset + Index)
       = Octet_At (Right, Right_Offset + Index);

   procedure Lemma_Same_Bytes_Suffix
     (Left         : String;
      Left_Offset  : Natural;
      Right        : String;
      Right_Offset : Natural;
      Count        : Natural;
      Dropped      : Natural)
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Left_Offset <= Left'Length
       and then Count <= Left'Length - Left_Offset
       and then Right_Offset <= Right'Length
       and then Count <= Right'Length - Right_Offset
       and then Same_Bytes (Left, Left_Offset, Right, Right_Offset, Count)
       and then Dropped <= Count,
     Post   =>
       Same_Bytes
         (Left,
          Left_Offset + Dropped,
          Right,
          Right_Offset + Dropped,
          Count - Dropped);

   procedure Lemma_Same_Bytes_Concatenation
     (Left         : String;
      Left_Offset  : Natural;
      Right        : String;
      Right_Offset : Natural;
      First_Count  : Natural;
      Second_Count : Natural)
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Left_Offset <= Left'Length
       and then First_Count <= Left'Length - Left_Offset
       and then Second_Count <= Left'Length - Left_Offset - First_Count
       and then Right_Offset <= Right'Length
       and then First_Count <= Right'Length - Right_Offset
       and then Second_Count <= Right'Length - Right_Offset - First_Count
       and then Same_Bytes
                  (Left, Left_Offset, Right, Right_Offset, First_Count)
       and then Same_Bytes
                  (Left,
                   Left_Offset + First_Count,
                   Right,
                   Right_Offset + First_Count,
                   Second_Count),
     Post   =>
       Same_Bytes
         (Left, Left_Offset, Right, Right_Offset, First_Count + Second_Count);

   procedure Lemma_Same_Bytes_Prefixes (Left, Right : String; Count : Natural)
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Count <= Left'Length
       and then Count <= Right'Length
       and then Same_Bytes (Left, 0, Right, 0, Count),
     Post   =>
       Same_Bytes
         (Prefix_Bytes (Left, Count),
          0,
          Prefix_Bytes (Right, Count),
          0,
          Count);

   procedure Lemma_Same_Bytes_Whole_Equality (Left, Right : String)
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Left'Length = Right'Length
       and then Same_Bytes (Left, 0, Right, 0, Left'Length),
     Post   => Left = Right;

   procedure Lemma_Encoding_Injective (Left, Right : String; Value : Text)
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Is_Valid_UTF_8 (Left)
       and then Is_Valid_UTF_8 (Right)
       and then Is_Encoding (Left, Value)
       and then Is_Encoding (Right, Value),
     Post   =>
       Left'Length = Right'Length
       and then Same_Bytes (Left, 0, Right, 0, Left'Length);

   procedure Lemma_Concatenation (Left, Right, Result : String)
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Is_Valid_UTF_8 (Left)
       and then Is_Valid_UTF_8 (Right)
       and then Left'Length <= Natural'Last - Right'Length
       and then Is_Byte_Concatenation (Left, Right, Result),
     Post   =>
       Is_Valid_UTF_8 (Result)
       and then Is_Concatenation (Model (Left), Model (Right), Model (Result));

   function Code_Point_Length (S : String) return Natural
   renames SPARK_UTF_8.Code_Point_Length;

   procedure Lemma_ASCII_Valid (S : String)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Is_ASCII (S),
     Post   => Is_Valid_UTF_8 (S) and then Code_Point_Length (S) = S'Length;

   function Element (S : String; Index : Positive) return Scalar_Value
   renames SPARK_UTF_8.Element;

   subtype Byte_Span is SPARK_UTF_8.Byte_Span;

   function Is_Valid_Byte_Span (S : String; Span : Byte_Span) return Boolean
   is (if Span.First = S'Length and then Span.Past_Last = S'Length
       then Is_Valid_UTF_8 (S)
       else SPARK_UTF_8.Is_Valid_Byte_Span (S, Span))
   with
     Post =>
       (if Is_Valid_Byte_Span'Result
        then
          Is_Valid_UTF_8 (S)
          and then Span.First <= Span.Past_Last
          and then Span.Past_Last <= S'Length);

   function Code_Point_Length (S : String; Span : Byte_Span) return Natural
   with
     Pre  => Is_Valid_Byte_Span (S, Span),
     Post => Code_Point_Length'Result <= Span.Past_Last - Span.First;

   function Model (S : String; Span : Byte_Span) return Text
   with
     Ghost => Static,
     Pre   => Is_Valid_Byte_Span (S, Span),
     Post  =>
       Scalar_Sequences.Length (Model'Result)
       = To_Big_Integer (Code_Point_Length (S, Span));

   function Slice (S : String; Span : Byte_Span) return String
   with
     Pre  => Is_Valid_Byte_Span (S, Span),
     Post =>
       (Runtime =>
          Slice'Result'First = 1
          and then Slice'Result'Length = Span.Past_Last - Span.First
          and then Code_Point_Length (Slice'Result)
                   = Code_Point_Length (S, Span)
          and then Is_Valid_UTF_8 (Slice'Result),
        Static  =>
          Same_Bytes (S, Span.First, Slice'Result, 0, Slice'Result'Length)
          and then Model (Slice'Result) = Model (S, Span));

   function To_Byte_Span
     (S : String; First : Positive; Count : Natural) return Byte_Span
   with
     Pre  =>
       Is_Valid_UTF_8 (S)
       and then First - 1 <= Code_Point_Length (S)
       and then Count <= Code_Point_Length (S) - (First - 1),
     Post =>
       (Runtime =>
          Is_Valid_Byte_Span (S, To_Byte_Span'Result)
          and then Code_Point_Length (S, To_Byte_Span'Result) = Count,
        Static  =>
          Is_Slice
            (Source => Model (S),
             First  => To_Big_Integer (First),
             Count  => To_Big_Integer (Count),
             Result => Model (Slice (S, To_Byte_Span'Result))));

   function Slice (S : String; First : Positive; Count : Natural) return String
   renames SPARK_UTF_8.Slice;

   function Find
     (S : String; Value : Scalar_Value; From : Positive := 1) return Natural
   with
     Pre  => Is_Valid_UTF_8 (S) and then From - 1 <= Code_Point_Length (S),
     Post =>
       (Runtime => Find'Result <= Code_Point_Length (S),
        Static  =>
          Is_First_Occurrence
            (Source => Model (S),
             Value  => Value,
             From   => To_Big_Integer (From),
             Result => To_Big_Integer (Find'Result)));

   function Reverse_Find (S : String; Value : Scalar_Value) return Natural
   with
     Pre  => Is_Valid_UTF_8 (S),
     Post =>
       (Runtime => Reverse_Find'Result <= Code_Point_Length (S),
        Static  =>
          Is_Last_Occurrence
            (Source => Model (S),
             Value  => Value,
             Result => To_Big_Integer (Reverse_Find'Result)));

   function Find
     (Haystack : String; Needle : String; From : Positive := 1) return Natural
   with
     Pre  =>
       Is_Valid_UTF_8 (Haystack)
       and then Is_Valid_UTF_8 (Needle)
       and then From - 1 <= Code_Point_Length (Haystack),
     Post =>
       (Runtime =>
          Find'Result = 0
          or else Find'Result - 1 <= Code_Point_Length (Haystack),
        Static  =>
          Is_First_Occurrence
            (Haystack => Model (Haystack),
             Needle   => Model (Needle),
             From     => To_Big_Integer (From),
             Result   => To_Big_Integer (Find'Result)));

   function Contains (Haystack : String; Needle : String) return Boolean
   with
     Pre  => Is_Valid_UTF_8 (Haystack) and then Is_Valid_UTF_8 (Needle),
     Post =>
       (Static =>
          Contains'Result
          = Unicode_Text.Models.Contains (Model (Haystack), Model (Needle)));

   subtype Cursor_Index is SPARK_UTF_8.Cursor_Index;
   use type Cursor_Index;

   type Split_State is private;

   function Split_Complete (State : Split_State) return Boolean;

   function Split_Model_Index (State : Split_State) return Cursor_Index;

   function Big_Split_Model_Index (State : Split_State) return Big_Positive
   with Ghost => Static;

   function Is_Valid_Split_State
     (Source : String; State : Split_State) return Boolean
   is (Is_Valid_UTF_8 (Source)
       and then Big_Split_Model_Index (State)
                <= Scalar_Sequences.Length (Model (Source)) + 1
       and then (if Split_Complete (State)
                 then
                   Big_Split_Model_Index (State)
                   = Scalar_Sequences.Length (Model (Source)) + 1))
   with Ghost => Static;

   function Start_Split return Split_State
   with
     Post =>
       not Split_Complete (Start_Split'Result)
       and then Split_Model_Index (Start_Split'Result) = 1;

   procedure Next
     (Source    : String;
      Separator : String;
      State     : in out Split_State;
      Segment   : out Byte_Span;
      Has_Value : out Boolean)
   with
     Pre  =>
       (Runtime =>
          Is_Valid_UTF_8 (Source)
          and then Is_Valid_UTF_8 (Separator)
          and then Separator'Length > 0,
        Static  => Is_Valid_Split_State (Source, State)),
     Post =>
       (Runtime =>
          Has_Value = not Split_Complete (State'Old)
          and then (if Has_Value then Is_Valid_Byte_Span (Source, Segment)),
        Static  =>
          Is_Valid_Split_State (Source, State)
          and then (if Has_Value
                    then
                      Is_Split_Step
                        (Source     => Model (Source),
                         Separator  => Model (Separator),
                         Segment    => Model (Source, Segment),
                         First      => Big_Split_Model_Index (State'Old),
                         Next_First => Big_Split_Model_Index (State),
                         Final      => Split_Complete (State))));

   procedure Next
     (Source    : String;
      Separator : Scalar_Value;
      State     : in out Split_State;
      Segment   : out Byte_Span;
      Has_Value : out Boolean)
   with
     Pre  =>
       (Runtime => Is_Valid_UTF_8 (Source),
        Static  => Is_Valid_Split_State (Source, State)),
     Post =>
       (Runtime =>
          Has_Value = not Split_Complete (State'Old)
          and then (if Has_Value then Is_Valid_Byte_Span (Source, Segment)),
        Static  =>
          Is_Valid_Split_State (Source, State)
          and then (if Has_Value
                    then
                      Is_Split_Step
                        (Source     => Model (Source),
                         Separator  => Separator,
                         Segment    => Model (Source, Segment),
                         First      => Big_Split_Model_Index (State'Old),
                         Next_First => Big_Split_Model_Index (State),
                         Final      => Split_Complete (State))));

   subtype Cursor_Type is SPARK_UTF_8.Cursor_Type;

   function Byte_Offset (Cursor : Cursor_Type) return Natural
   renames SPARK_UTF_8.Byte_Offset;

   function Model_Index (Cursor : Cursor_Type) return Cursor_Index
   renames SPARK_UTF_8.Scalar_Index;

   function Big_Model_Index (Cursor : Cursor_Type) return Big_Positive
   renames SPARK_UTF_8.Big_Scalar_Index;

   function Is_Valid_Cursor (S : String; Cursor : Cursor_Type) return Boolean
   renames SPARK_UTF_8.Is_Valid_Cursor;

   function First (S : String) return Cursor_Type renames SPARK_UTF_8.First;

   function Has_Element (S : String; Cursor : Cursor_Type) return Boolean
   renames SPARK_UTF_8.Has_Element;

   procedure Next
     (S : String; Cursor : in out Cursor_Type; Value : out Scalar_Value)
   with
     Pre  =>
       (Runtime => Is_Valid_UTF_8 (S) and then Byte_Offset (Cursor) < S'Length,
        Static  => Is_Valid_Cursor (S, Cursor)),
     Post =>
       (Runtime =>
          Model_Index (Cursor) = Model_Index (Cursor'Old) + 1
          and then Byte_Offset (Cursor)
                   = Byte_Offset (Cursor'Old)
                     + Natural (Encoding_Width (Value))
          and then Byte_Offset (Cursor)
                   = Byte_Offset (Cursor'Old)
                     + Sequence_Width_At (S, Byte_Offset (Cursor'Old))
          and then Value = Decode_One (S, Byte_Offset (Cursor'Old)).Value
          and then Byte_Offset (Cursor) > Byte_Offset (Cursor'Old),
        Static  =>
          Is_Valid_Cursor (S, Cursor)
          and then Big_Model_Index (Cursor) = Big_Model_Index (Cursor'Old) + 1
          and then Value
                   = Scalar_Sequences.Get
                       (Model (S), Big_Model_Index (Cursor'Old)));

   subtype Comparison_Result is SPARK_UTF_8.Comparison_Result;
   function Less return Comparison_Result renames SPARK_UTF_8.Less;
   function Equal return Comparison_Result renames SPARK_UTF_8.Equal;
   function Greater return Comparison_Result renames SPARK_UTF_8.Greater;

   function Is_Prefix (Prefix, Whole : String) return Boolean
   renames SPARK_UTF_8.Is_Prefix;

   function Is_Suffix (Suffix, Whole : String) return Boolean
   renames SPARK_UTF_8.Is_Suffix;

   function Compare (Left, Right : String) return Comparison_Result
   renames SPARK_UTF_8.Compare;

   procedure Lemma_Equality (Left, Right : String)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Is_Valid_UTF_8 (Left) and then Is_Valid_UTF_8 (Right),
     Post   => (Left = Right) = (Model (Left) = Model (Right));

   procedure Lemma_Prefix (Prefix, Whole : String)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Is_Valid_UTF_8 (Prefix) and then Is_Valid_UTF_8 (Whole),
     Post   =>
       Is_Prefix (Prefix, Whole)
       = Unicode_Text.Models.Is_Prefix (Model (Prefix), Model (Whole));

   procedure Lemma_Suffix (Suffix, Whole : String)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Is_Valid_UTF_8 (Suffix) and then Is_Valid_UTF_8 (Whole),
     Post   =>
       Is_Suffix (Suffix, Whole)
       = Unicode_Text.Models.Is_Suffix (Model (Suffix), Model (Whole));

   procedure Lemma_Comparison (Left, Right : String)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Is_Valid_UTF_8 (Left) and then Is_Valid_UTF_8 (Right),
     Post   =>
       (case Compare (Left, Right) is
          when Less    =>
            Is_Lexicographically_Less (Model (Left), Model (Right)),
          when Equal   => Model (Left) = Model (Right),
          when Greater =>
            Is_Lexicographically_Less (Model (Right), Model (Left)));

   function Validate (S : String) return Validation_Result
   renames SPARK_UTF_8.Validate;

   procedure Lemma_Encoding_Unique (S : String; Left, Right : Text)
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Is_Valid_UTF_8 (S)
       and then Is_Encoding (S, Left)
       and then Is_Encoding (S, Right),
     Post   => Left = Right;

   procedure Lemma_Encode_Decode (Value : Scalar_Value)
   with
     Ghost  => Static,
     Global => null,
     Post   =>
       Is_Valid_UTF_8 (Encode_One (Value))
       and then Decode_One (Encode_One (Value), 0).Value = Value
       and then Decode_One (Encode_One (Value), 0).Width
                = Encoding_Width (Value)
       and then Model (Encode_One (Value)) = [Value];

private
   procedure Lemma_Decode_Encode_At (S : String; Offset : Natural)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Offset < S'Length and then Valid_At (S, Offset),
     Post   =>
       Decode_One (S, Offset).Width
       = Encoding_Width (Decode_One (S, Offset).Value)
       and then (for all I in
                   Natural
                     range 0 .. Natural (Decode_One (S, Offset).Width) - 1 =>
                   Octet_At (S, Offset + I)
                   = Octet_At (Encode_One (Decode_One (S, Offset).Value), I))
       and then (for all I in
                   Natural
                     range 0 .. Natural (Decode_One (S, Offset).Width) - 1 =>
                   S (S'First + Offset + I)
                   = Encode_One (Decode_One (S, Offset).Value) (1 + I));

   package Cursor_Index_Conversions is new Signed_Conversions (Cursor_Index);

   type Split_State is record
      Index : Cursor_Index := 1;
      Done  : Boolean := False;
   end record;

   function Split_Complete (State : Split_State) return Boolean
   is (State.Done);

   function Split_Model_Index (State : Split_State) return Cursor_Index
   is (State.Index);

   function Big_Split_Model_Index (State : Split_State) return Big_Positive
   is (Cursor_Index_Conversions.To_Big_Integer (State.Index));

end Unicode_Text.UTF_8;
