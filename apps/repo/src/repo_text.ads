package Repo_Text
  with SPARK_Mode, Pure, Always_Terminates
is
   --  All public positions are zero-based byte boundaries in a 1-based buffer.
   Max_Bytes : constant := 64 * 1024 * 1024;
   subtype Offset is Natural range 0 .. Max_Bytes;
   function Supported (Text : String) return Boolean
   is (Text'First = 1 and then Text'Length <= Max_Bytes);

   function Matches (Text, Pattern : String; Pos, Stop : Offset) return Boolean
   is (Pos <= Stop
       and then Pattern'Length <= Stop - Pos
       and then Text (Pos + 1 .. Pos + Pattern'Length) = Pattern)
   with Pre => Supported (Text) and then Stop <= Text'Length;

   --  First match in [From, Stop), or Stop if every candidate fails.
   function Find (Text, Pattern : String; From, Stop : Offset) return Offset
   with
     Pre  =>
       Supported (Text)
       and then From <= Stop
       and then Stop <= Text'Length
       and then Pattern'Length > 0,
     Post =>
       Find'Result in From .. Stop
       and then (if Find'Result < Stop
                 then Matches (Text, Pattern, Find'Result, Stop))
       and then (for all I in From .. Find'Result - 1 =>
                   not Matches (Text, Pattern, I, Stop));

   type Hit_Array is array (Positive range <>) of Offset;
   --  Enumerate all occurrences (including overlaps) in order. A full page
   --  resumes one byte after its last hit; a short page certifies exhaustion.
   procedure Page
     (Text, Pattern : String;
      From, Stop    : Offset;
      Hits          : out Hit_Array;
      Used          : out Natural;
      Resume        : out Offset)
   with
     Pre  =>
       Supported (Text)
       and then Pattern'Length > 0
       and then From <= Stop
       and then Stop <= Text'Length
       and then Hits'First = 1
       and then Hits'Length in 1 .. Max_Bytes,
     Post =>
       Used <= Hits'Length
       and then Resume in From .. Stop
       and then (for all I in 1 .. Used =>
                   Hits (I) in From .. Stop - 1
                   and then (if I > 1 then Hits (I) > Hits (I - 1))
                   and then Hits (I)
                            = Find
                                (Text,
                                 Pattern,
                                 (if I = 1 then From else Hits (I - 1) + 1),
                                 Stop))
       and then (if Used < Hits'Length
                 then
                   Resume = Stop
                   and then Find
                              (Text,
                               Pattern,
                               (if Used = 0 then From else Hits (Used) + 1),
                               Stop)
                            = Stop
                 else Resume = Hits (Used) + 1);

   --  LF count in a prefix, used only in specifications.
   function Line_Feeds (Text : String; Pos : Offset) return Offset
   is (if Pos = 0
       then 0
       else
         Line_Feeds (Text, Pos - 1) + (if Text (Pos) = ASCII.LF then 1 else 0))
   with
     Ghost,
     Pre                => Supported (Text) and then Pos <= Text'Length,
     Post               => Line_Feeds'Result <= Pos,
     Subprogram_Variant => (Decreases => Pos);

   function Line_At (Text : String; Pos : Offset) return Positive
   with
     Pre  => Supported (Text) and then Pos <= Text'Length,
     Post => Line_At'Result = 1 + Line_Feeds (Text, Pos);

   --  Consume Count LF terminators, stopping early only at EOF.
   function Advance
     (Text : String; From : Offset; Count : Natural) return Offset
   with
     Pre  => Supported (Text) and then From <= Text'Length,
     Post =>
       Advance'Result in From .. Text'Length
       and then (if Count = 0 then Advance'Result = From)
       and then Line_Feeds (Text, Advance'Result) - Line_Feeds (Text, From)
                <= Count
       and then (if Advance'Result < Text'Length
                 then
                   Line_Feeds (Text, Advance'Result) - Line_Feeds (Text, From)
                   = Count)
       and then (if Advance'Result > From and then Advance'Result < Text'Length
                 then Text (Advance'Result) = ASCII.LF)
       and then (if Advance'Result > From
                 then
                   Line_Feeds (Text, Advance'Result - 1)
                   - Line_Feeds (Text, From)
                   < Count);

   function Replace
     (Text : String; First, Stop : Offset; Bytes : String) return String
   with
     Pre  =>
       Supported (Text)
       and then Supported (Bytes)
       and then First <= Stop
       and then Stop <= Text'Length
       and then Bytes'Length <= Max_Bytes - (Text'Length - (Stop - First)),
     Post =>
       Supported (Replace'Result)
       and then Replace'Result
                = Text (1 .. First) & Bytes & Text (Stop + 1 .. Text'Last);
end Repo_Text;
