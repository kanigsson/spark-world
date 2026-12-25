--  Ordered substring matching. A matcher owns its bytecode and stores
--  no mutable matching state, even when a subexpression is captured.

package Spark_Regpat
  with SPARK_Mode, Preelaborate, Always_Terminates
is
   Expression_Error : exception;

   Max_Paren_Count  : constant := 255;
   Max_Curly_Repeat : constant := 32_767;
   Max_Program_Size : constant := 2**15 - 1;

   type Program_Size is range 0 .. Max_Program_Size with Size => 16;
   Auto_Size                                               : constant := 0;
   type Regexp_Flags is mod 256 with Size => 8;
   No_Flags, Case_Insensitive, Single_Line, Multiple_Lines :
     constant Regexp_Flags;

   subtype Match_Count is Natural range 0 .. Max_Paren_Count;
   type Match_Location is record
      First : Natural := 0;
      Last  : Natural := 0;
   end record;
   type Match_Array is array (Match_Count range <>) of Match_Location;
   No_Match    : constant Match_Location := (0, 0);
   type Pattern_Matcher (Size : Program_Size) is private;
   Never_Match : constant Pattern_Matcher;

   --  Proof interface. Answer is the first successful path at the
   --  earliest admissible start, including all subexpression captures.
   package Model
     with Ghost => Static
   is
      function Legal
        (Expression : String; Flags : Regexp_Flags) return Boolean;
      function Needed
        (Expression : String; Flags : Regexp_Flags) return Program_Size
      with Post => Needed'Result > 0;
      function Groups
        (Expression : String; Flags : Regexp_Flags) return Match_Count;
      function Captures (Self : Pattern_Matcher) return Match_Count;
      function Describes
        (Self : Pattern_Matcher; Expression : String; Flags : Regexp_Flags)
         return Boolean;
      function Translation
        (Expression : String; Flags : Regexp_Flags; Capacity : Program_Size)
         return Pattern_Matcher
      with
        Post =>
          Translation'Result.Size = Capacity
          and then (if Legal (Expression, Flags)
                      and then Capacity >= Needed (Expression, Flags)
                    then
                      Captures (Translation'Result)
                      = Groups (Expression, Flags)
                      and then Describes
                                 (Translation'Result, Expression, Flags));

      subtype All_Matches is Match_Array (0 .. Max_Paren_Count);
      function Answer
        (Self       : Pattern_Matcher;
         Data       : String;
         Data_First : Integer;
         Data_Last  : Positive) return All_Matches;
      function Found (M : All_Matches) return Boolean
      is (M (0) /= No_Match);
      function Position (M : All_Matches; Data : String) return Natural
      is (if Found (M) then M (0).First else Positive'Max (1, Data'First) - 1);

      --  Trial at an exact Ada index without searching later positions.
      function At_Index
        (Self       : Pattern_Matcher;
         Data       : String;
         Data_First : Integer;
         Data_Last  : Positive;
         Index      : Positive) return All_Matches;

      function Contains_Groups
        (M : All_Matches; Count : Match_Count) return Boolean
      is (for all I in 1 .. Max_Paren_Count =>
            M (I) = No_Match
            or else (I <= Count
                     and then M (I).First > 0
                     and then M (I).First >= M (0).First
                     and then M (I).Last in M (I).First - 1 .. M (0).Last));

      function Consistent
        (M          : All_Matches;
         Count      : Match_Count;
         Data       : String;
         Data_First : Integer;
         Data_Last  : Positive) return Boolean
      is (if not Found (M)
          then (for all R of M => R = No_Match)
          else
            M (0).First >= Positive'Max (1, Data'First)
            and then M (0).First >= Data_First
            and then M (0).Last >= M (0).First - 1
            and then M (0).Last <= Data_Last
            and then M (0).Last
                     <= Integer'Max
                          (Data'Last, Positive'Max (1, Data'First) - 1)
            and then Contains_Groups (M, Count));

      --  Containment, clearing on failure, and absence of any earlier
      --  match. The assertion applies also to empty and shifted strings.
      procedure Lemma_Selection
        (Self       : Pattern_Matcher;
         Data       : String;
         Data_First : Integer;
         Data_Last  : Positive)
      with
        Post =>
          (declare
             M : constant All_Matches :=
               Answer (Self, Data, Data_First, Data_Last);
           begin
             Consistent (M, Captures (Self), Data, Data_First, Data_Last)
             and then (if Found (M)
                       then
                         At_Index
                           (Self, Data, Data_First, Data_Last, M (0).First)
                         = M)
             and then (for all I in Positive =>
                         (if not Found (M) or else I < M (0).First
                          then
                            not Found
                                  (At_Index
                                     (Self,
                                      Data,
                                      Data_First,
                                      Data_Last,
                                      I)))));

      function Fits (Expression : String; Size : Program_Size) return Boolean
      is (Size = Auto_Size or else Size >= Needed (Expression, 0));
      --  Match semantics are independent of the size of the buffer.
      --  Any complete encoding of the source has this ordered result.
      function Search
        (Expression, Data : String;
         Flags            : Regexp_Flags;
         Data_First       : Integer;
         Data_Last        : Positive) return All_Matches;

      procedure Lemma_Search
        (Self             : Pattern_Matcher;
         Expression, Data : String;
         Flags            : Regexp_Flags;
         Data_First       : Integer;
         Data_Last        : Positive)
      with
        Pre  => Describes (Self, Expression, Flags),
        Post =>
          Legal (Expression, Flags)
          and then Answer (Self, Data, Data_First, Data_Last)
                   = Search (Expression, Data, Flags, Data_First, Data_Last);

      function Quote_Length (Str : String) return Long_Long_Integer
      with
        Post =>
          Quote_Length'Result
          in Long_Long_Integer (Str'Length)
           .. 2 * Long_Long_Integer (Str'Length);
      function Escaped (Str : String) return String
      with
        Pre  => Quote_Length (Str) <= Long_Long_Integer (Natural'Last),
        Post =>
          Escaped'Result'First = 1
          and then Long_Long_Integer (Escaped'Result'Last)
                   = Quote_Length (Str);
      function Quoting (Str, Result : String) return Boolean
      is (Result'First = 1
          and then Long_Long_Integer (Result'Last) = Quote_Length (Str)
          and then Result = Escaped (Str));

      --  Literal search has no dependency on parsing or matching rules.
      --  All offsets are relative to the very first byte of Data.
      function Occurs (Str, Data : String; Base : Natural) return Boolean
      is (Base <= Data'Length
          and then Str'Length <= Data'Length - Base
          and then (for all I in 0 .. Str'Length - 1 =>
                      Str (Str'First + I) = Data (Data'First + (Base + I))));

      function Find_Literal
        (Str, Data : String; Base : Natural := 0) return Match_Location
      is (if Base > Data'Length
            or else Base > Natural'Last - Positive'Max (1, Data'First)
          then No_Match
          elsif Occurs (Str, Data, Base)
          then
            (Positive'Max (1, Data'First) + Base,
             Positive'Max (1, Data'First) - 1 + (Base + Str'Length))
          else Find_Literal (Str, Data, Base + 1))
      with Subprogram_Variant => (Increases => Base);

      function Literal_Size (Str : String) return Long_Long_Integer
      with
        Post =>
          Literal_Size'Result
          in Long_Long_Integer (Str'Length)
           .. 2 * Long_Long_Integer (Str'Length);

      procedure Lemma_Quote (Str, Expression, Data : String)
      with
        Pre  =>
          Quoting (Str, Expression)
          and then (for all C of Str => C /= ASCII.NUL),
        Post =>
          Legal (Expression, No_Flags)
          = (Literal_Size (Str) <= Max_Program_Size)
          and then (if Legal (Expression, No_Flags)
                    then
                      Groups (Expression, No_Flags) = 0
                      and then Search
                                 (Expression,
                                  Data,
                                  No_Flags,
                                  -1,
                                  Positive'Last)
                               = All_Matches'
                                   (0      => Find_Literal (Str, Data),
                                    others => No_Match));
   end Model;

   function Compile
     (Expression : String; Flags : Regexp_Flags := No_Flags)
      return Pattern_Matcher
   with
     Side_Effects,
     Global            => null,
     Exceptional_Cases =>
       (Expression_Error => not Model.Legal (Expression, Flags)),
     Post              =>
       (Static =>
          Model.Legal (Expression, Flags)
          and then Compile'Result
                   = Model.Translation
                       (Expression, Flags, Model.Needed (Expression, Flags)));

   procedure Compile
     (Matcher              : out Pattern_Matcher;
      Expression           : String;
      Final_Code_Size      : out Program_Size;
      Flags                : Regexp_Flags := No_Flags;
      Error_When_Too_Small : Boolean := True)
   with
     Global            => null,
     Exceptional_Cases =>
       (Expression_Error => not Model.Legal (Expression, Flags),
        Storage_Error    =>
          Model.Legal (Expression, Flags)
          and then Error_When_Too_Small
          and then Matcher.Size'Old > 0
          and then Matcher.Size'Old < Model.Needed (Expression, Flags)),
     Post              =>
       (Static =>
          Model.Legal (Expression, Flags)
          and then Final_Code_Size = Model.Needed (Expression, Flags)
          and then (not Error_When_Too_Small
                    or Matcher.Size = 0
                    or Matcher.Size >= Final_Code_Size)
          and then Matcher
                   = Model.Translation (Expression, Flags, Matcher.Size));

   procedure Compile
     (Matcher    : out Pattern_Matcher;
      Expression : String;
      Flags      : Regexp_Flags := No_Flags)
   with
     Global            => null,
     Exceptional_Cases =>
       (Expression_Error => not Model.Legal (Expression, Flags),
        Storage_Error    =>
          Model.Legal (Expression, Flags)
          and then Matcher.Size'Old < Model.Needed (Expression, Flags)),
     Post              =>
       (Static =>
          Model.Legal (Expression, Flags)
          and then Matcher.Size >= Model.Needed (Expression, Flags)
          and then Matcher
                   = Model.Translation (Expression, Flags, Matcher.Size));

   function Paren_Count (Regexp : Pattern_Matcher) return Match_Count
   with
     Inline,
     Post => (Static => Paren_Count'Result = Model.Captures (Regexp));

   function Quote (Str : String) return String
   with
     Side_Effects,
     Global            => null,
     Exceptional_Cases =>
       (Constraint_Error =>
          Model.Quote_Length (Str) > Long_Long_Integer (Natural'Last)),
     Post              =>
       (Static =>
          Quote'Result'First = 1
          and then Model.Quoting (Str, Quote'Result)
          and then Long_Long_Integer (Quote'Result'Length)
                   = Model.Quote_Length (Str));

   procedure Match
     (Expression, Data : String;
      Matches          : out Match_Array;
      Size             : Program_Size := Auto_Size;
      Data_First       : Integer := -1;
      Data_Last        : Positive := Positive'Last)
   with
     Global            => null,
     Exceptional_Cases =>
       (Expression_Error => not Model.Legal (Expression, No_Flags),
        Storage_Error    =>
          Model.Legal (Expression, No_Flags)
          and then not Model.Fits (Expression, Size)),
     Post              =>
       (Static =>
          Model.Legal (Expression, No_Flags)
          and then Model.Fits (Expression, Size)
          and then (for all I in Matches'Range =>
                      Matches (I)
                      = Model.Search
                          (Expression, Data, No_Flags, Data_First, Data_Last)
                             (I)));

   function Match
     (Expression, Data : String;
      Size             : Program_Size := Auto_Size;
      Data_First       : Integer := -1;
      Data_Last        : Positive := Positive'Last) return Natural
   with
     Side_Effects,
     Global            => null,
     Exceptional_Cases =>
       (Expression_Error => not Model.Legal (Expression, No_Flags),
        Storage_Error    =>
          Model.Legal (Expression, No_Flags)
          and then not Model.Fits (Expression, Size)),
     Post              =>
       (Static =>
          Model.Legal (Expression, No_Flags)
          and then Model.Fits (Expression, Size)
          and then Match'Result
                   = Model.Position
                       (Model.Search
                          (Expression, Data, No_Flags, Data_First, Data_Last),
                        Data));

   function Match
     (Expression, Data : String;
      Size             : Program_Size := Auto_Size;
      Data_First       : Integer := -1;
      Data_Last        : Positive := Positive'Last) return Boolean
   with
     Side_Effects,
     Global            => null,
     Exceptional_Cases =>
       (Expression_Error => not Model.Legal (Expression, No_Flags),
        Storage_Error    =>
          Model.Legal (Expression, No_Flags)
          and then not Model.Fits (Expression, Size)),
     Post              =>
       (Static =>
          Model.Legal (Expression, No_Flags)
          and then Model.Fits (Expression, Size)
          and then Match'Result
                   = Model.Found
                       (Model.Search
                          (Expression,
                           Data,
                           No_Flags,
                           Data_First,
                           Data_Last)));

   function Match
     (Self       : Pattern_Matcher;
      Data       : String;
      Data_First : Integer := -1;
      Data_Last  : Positive := Positive'Last) return Natural
   with
     Inline,
     Post =>
       (Static =>
          Match'Result
          = Model.Position
              (Model.Answer (Self, Data, Data_First, Data_Last), Data));

   function Match
     (Self       : Pattern_Matcher;
      Data       : String;
      Data_First : Integer := -1;
      Data_Last  : Positive := Positive'Last) return Boolean
   with
     Inline,
     Post =>
       (Static =>
          Match'Result
          = Model.Found (Model.Answer (Self, Data, Data_First, Data_Last)));

   procedure Match
     (Self       : Pattern_Matcher;
      Data       : String;
      Matches    : out Match_Array;
      Data_First : Integer := -1;
      Data_Last  : Positive := Positive'Last)
   with
     Post =>
       (Static =>
          (for all I in Matches'Range =>
             Matches (I)
             = Model.Answer (Self, Data, Data_First, Data_Last) (I)));

   procedure Dump (Self : Pattern_Matcher);

private
   No_Flags         : constant Regexp_Flags := 0;
   Case_Insensitive : constant Regexp_Flags := 1;
   Single_Line      : constant Regexp_Flags := 2;
   Multiple_Lines   : constant Regexp_Flags := 4;
   type Octet is mod 256 with Size => 8;
   type Tape is array (Program_Size range <>) of Octet;
   subtype Address is Natural range 0 .. Max_Program_Size;
   type Pattern_Matcher (Size : Program_Size) is record
      Flags       : Regexp_Flags := No_Flags;
      Count       : Match_Count := 0;
      Valid       : Boolean := False;
      Alternation : Boolean := False;
      Used, Peak  : Address := 0;
      Code        : Tape (1 .. Size) := [others => 0];
   end record;
   --  Keep the fixed header to ten bytes. Addresses are stored in
   --  16 bits and evaluated as Natural so cursor arithmetic has headroom.
   for Pattern_Matcher use
     record
       Size at 0 range 0 .. 15;
       Flags at 2 range 0 .. 7;
       Count at 3 range 0 .. 7;
       Valid at 4 range 0 .. 7;
       Alternation at 5 range 0 .. 7;
       Used at 6 range 0 .. 15;
       Peak at 8 range 0 .. 15;
     end record;
   Never_Match      : constant Pattern_Matcher := (Size => 0, others => <>);
   function Enabled (Self : Pattern_Matcher) return Boolean
   is (Self.Valid and Self.Size > 0 and Self.Used <= Natural (Self.Size))
   with Inline;
   function Caseless (Flags : Regexp_Flags) return Boolean
   is ((Flags and Case_Insensitive) /= 0)
   with Inline;
end Spark_Regpat;
