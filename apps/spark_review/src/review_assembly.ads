with Line_Interning;        use Line_Interning;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Review_Style;
with Review_Text;
with Text_Lines;
with Spark_Diffs;           use Spark_Diffs;
with Diff_Hunks;            use Diff_Hunks;
with Unified_Syntax;

package Review_Assembly
  with SPARK_Mode, Always_Terminates
is
   type Row is record
      Text                                                : Unbounded_String;
      Kind                                                :
        Review_Style.Polarity := Review_Style.Context;
      File_Start, Hunk_Start, Alternative_Start, Metadata : Boolean := False;
      --  Byte range for highlighting a source row (excluding its LF).
      First, Last                                         : Natural := 0;
   end record;
   type Rows is array (Positive range <>) of Row;
   --  GNATprove's built-in logical equality is substitutive even for
   --  private components such as Unbounded_String. Compare rows pointwise
   --  so unused capacity outside a slice never participates in equality.
   function Identical (Left, Right : Row) return Boolean
   with Ghost, Import, Global => null, Annotate => (GNATprove, Logical_Equal);
   function Same (Left, Right : Rows) return Boolean
   is (Left'First = Right'First
       and then Left'Last = Right'Last
       and then (for all I in Left'Range => Identical (Left (I), Right (I))))
   with Ghost;

   type Rows_Ref is access Rows;
   type Block is record
      Items : Rows_Ref;
      Last  : Natural := 0;
   end record;
   type Changes is array (Positive range <>) of Block;

   --  Rebase slices before calling the byte-exact escaping primitive.
   function Safe (Text : String) return String
   with
     Global => null,
     Pre    => Text'Length <= Review_Text.Max_Input,
     Post   =>
       Safe'Result'First = 1
       and then Safe'Result'Length <= 4 * Text'Length
       and then Safe'Result
                = Review_Text.Model (Normalize (Text), Text'Length);

   function Meta
     (Text                                      : String;
      File_Start, Hunk_Start, Alternative_Start : Boolean := False) return Row
   is ((Text              => To_Unbounded_String (Text),
        File_Start        => File_Start,
        Alternative_Start => Alternative_Start,
        Hunk_Start        => Hunk_Start,
        Metadata          => True,
        others            => <>));

   type File_Kind is (Silent, Diagnostic, Binary, Mode_Only, Text_Change);
   function Classify
     (Old, New_Text : String; Force_Header, Binary, Diagnostic : Boolean)
      return File_Kind
   is (if Diagnostic
       then Review_Assembly.Diagnostic
       elsif Old = New_Text and then not Force_Header
       then Silent
       elsif Binary
         or else (for some C of Old => C = ASCII.NUL)
         or else (for some C of New_Text => C = ASCII.NUL)
       then Review_Assembly.Binary
       elsif Old = New_Text
       then Mode_Only
       else Text_Change);

   type Comparison_View is (Ordinary, Recorded_Alternative, Clean_Examples);
   type File_Info is record
      Kind                      : File_Kind;
      Old_Name, New_Name, Extra : Unbounded_String;
      View                      : Comparison_View := Ordinary;
   end record;

   function Fits (Info : File_Info) return Boolean
   is (Length (Info.Old_Name) <= Review_Text.Max_Input
       and then Length (Info.New_Name) <= Review_Text.Max_Input
       and then Length (Info.Extra) <= Review_Text.Max_Input);

   function Path (Name : String; Prefix : String) return String
   is (if Name = "/dev/null" then Name else Prefix & Safe (Name))
   with
     Pre  =>
       Name'Length <= Review_Text.Max_Input
       and then Prefix'First = 1
       and then Prefix'Length = 2,
     Post => Path'Result'Length <= 2 + 4 * Review_Text.Max_Input;

   function Headers (Info : File_Info) return Rows
   is (declare
         Old      : constant String := To_String (Info.Old_Name);
         New_Name : constant String := To_String (Info.New_Name);
         Extra    : constant String := Safe (To_String (Info.Extra));
       begin
         (if Info.Kind = Silent
          then []
          elsif Info.View /= Ordinary and then Info.Kind = Text_Change
          then
            [Meta
               ("AMBIGUOUS MERGE  " & Safe (New_Name),
                File_Start        => True,
                Alternative_Start => True),
             Meta (Extra),
             Meta
               (if Info.View = Recorded_Alternative
                then "--- recorded"
                else "--- clean example 1"),
             Meta
               (if Info.View = Recorded_Alternative
                then "+++ clean alternative"
                else "+++ clean example 2")]
          elsif Info.Kind = Diagnostic
          then
            [Meta ("file: " & Safe (New_Name), File_Start => True),
             Meta (Extra)]
          else
            Rows'
              ([Meta
                  ("diff --git a/" & Safe (Old) & " b/" & Safe (New_Name),
                   File_Start => True)])
            & (if Extra = "" then Rows'([]) else [Meta (Extra)])
            & Rows'
                (case Info.Kind is
                   when Binary      => [Meta ("Binary file change")],
                   when Text_Change =>
                     [Meta ("--- " & Path (Old, "a/")),
                      Meta ("+++ " & Path (New_Name, "b/"))],
                   when others      => [])))
   with
     Pre  => Fits (Info),
     Post => Headers'Result'First = 1 and then Headers'Result'Last in 0 .. 4;

   --  A script and grouped runs supplied by Text_Diffs and Diff_Hunks.
   function Valid_Edit (E : Edit; A, B : Text_Lines.Boundaries) return Boolean
   is (if E.Kind = Delete then E.Source < A'Last else E.Target < B'Last);

   function Indexed
     (Text : String; Ends : Text_Lines.Boundaries) return Boolean
   is (Text'First = 1
       and then Text'Length <= Review_Text.Max_Input
       and then Ends'First = 0
       and then Ends'Last in 0 .. Text'Length
       and then (for all I in 1 .. Ends'Last =>
                   Ends (I - 1) < Ends (I) and then Ends (I) <= Text'Length));

   function Line
     (K : Edit_Kind; Text : String; First, Last : Positive) return Rows
   is (declare
         Missing : constant Boolean := Text (Last) /= ASCII.LF;
         Stop    : constant Natural := (if Missing then Last else Last - 1);
         Prefix  : constant Character :=
           (case K is
              when Keep   => ' ',
              when Delete => '-',
              when Insert => '+');
         Item    : constant Row :=
           (Text   =>
              Prefix & To_Unbounded_String (Safe (Text (First .. Stop))),
            Kind   =>
              (case K is
                 when Keep   => Review_Style.Context,
                 when Delete => Review_Style.Removed,
                 when Insert => Review_Style.Added),
            First  => First,
            Last   => Stop,
            others => <>);
       begin
         (if Missing
          then [Item, Meta ("\ No newline at end of file")]
          else [Item]))
   with
     Pre  =>
       Text'First = 1
       and then Text'Length <= Review_Text.Max_Input
       and then First in 1 .. Last
       and then Last in Text'Range,
     Post => Line'Result'First = 1 and then Line'Result'Length in 1 .. 2;

   function Source
     (E : Edit; Old, New_Text : String; A, B : Text_Lines.Boundaries)
      return Rows
   is (if E.Kind = Delete
       then Line (E.Kind, Old, A (E.Source) + 1, A (E.Source + 1))
       else Line (E.Kind, New_Text, B (E.Target) + 1, B (E.Target + 1)))
   with
     Pre  =>
       Indexed (Old, A)
       and then Indexed (New_Text, B)
       and then Valid_Edit (E, A, B),
     Post => Source'Result'First = 1 and then Source'Result'Length in 1 .. 2;

   function Valid_Run (S : Script; G : Hunk) return Boolean
   is (G.First in S'Range
       and then G.Last in G.First .. S'Last
       and then Source_After (S (G.Last))
                in S (G.First).Source .. Unified_Syntax.Max_Input
       and then Target_After (S (G.Last))
                in S (G.First).Target .. Unified_Syntax.Max_Input
       and then (Source_After (S (G.Last)) > S (G.First).Source
                 or else Target_After (S (G.Last)) > S (G.First).Target));

   function Heading (S : Script; G : Hunk) return Row
   is (Meta
         (Unified_Syntax.Image
            ((S (G.First).Source,
              Source_After (S (G.Last)) - S (G.First).Source),
             (S (G.First).Target,
              Target_After (S (G.Last)) - S (G.First).Target)),
          Hunk_Start => True))
   with Pre => Valid_Run (S, G);

   function Valid_Input
     (Old, New_Text : String; A, B : Text_Lines.Boundaries; S : Script)
      return Boolean
   is (Indexed (Old, A)
       and then Indexed (New_Text, B)
       and then S'First = 1
       and then S'Length <= 2 * Review_Text.Max_Input
       and then (for all E of S => Valid_Edit (E, A, B)))
   with Ghost;

   function Ordered (S : Script; H : Hunks) return Boolean
   is (H'First = 1
       and then H'Length <= S'Length
       and then (for all I in H'Range =>
                   Valid_Run (S, H (I))
                   and then (I = 1 or else H (I - 1).Last < H (I).First)))
   with Ghost;

   --  A run consists of its range header followed by the source rows
   --  through edit I. Each edit contributes one row and possibly a marker.
   function Run_Model
     (Old, New_Text : String;
      A, B          : Text_Lines.Boundaries;
      S             : Script;
      G             : Hunk;
      I             : Natural) return Rows
   is (if I < G.First
       then [Heading (S, G)]
       else
         Run_Model (Old, New_Text, A, B, S, G, I - 1)
         & Source (S (I), Old, New_Text, A, B))
   with
     Ghost,
     Subprogram_Variant => (Decreases => I),
     Pre                =>
       Valid_Input (Old, New_Text, A, B, S)
       and then Valid_Run (S, G)
       and then I in G.First - 1 .. G.Last,
     Post               =>
       Run_Model'Result'First = 1
       and then Run_Model'Result'Length <= 1 + 2 * (I + 1 - G.First);

   --  Bound storage by the visible edits, not the size of the input files.
   --  Allow one heading per run and a possible marker per visible edit.
   function Budget (S : Script; H : Hunks; N : Natural) return Natural
   is (if N = 0
       then 0
       else Budget (S, H, N - 1) + 1 + 2 * (H (N).Last + 1 - H (N).First))
   with
     Ghost,
     Subprogram_Variant => (Decreases => N),
     Pre                =>
       S'First = 1
       and then S'Length <= 2 * Review_Text.Max_Input
       and then Ordered (S, H)
       and then N <= H'Length,
     Post               =>
       Budget'Result <= (if N = 0 then 0 else 3 * H (N).Last);

   --  The file headers followed by the first N complete hunks.
   function File_Model
     (Info          : File_Info;
      Old, New_Text : String;
      A, B          : Text_Lines.Boundaries;
      S             : Script;
      H             : Hunks;
      N             : Natural) return Rows
   is (if N = 0
       then Headers (Info)
       else
         File_Model (Info, Old, New_Text, A, B, S, H, N - 1)
         & Run_Model (Old, New_Text, A, B, S, H (N), H (N).Last))
   with
     Ghost,
     Subprogram_Variant => (Decreases => N),
     Pre                =>
       Fits (Info)
       and then Valid_Input (Old, New_Text, A, B, S)
       and then Ordered (S, H)
       and then N <= H'Length,
     Post               =>
       File_Model'Result'First = 1
       and then File_Model'Result'Length <= 4 + Budget (S, H, N);

   procedure Build_File
     (Info          : File_Info;
      Old, New_Text : String;
      A, B          : Text_Lines.Boundaries;
      S             : Script;
      H             : Hunks;
      Output        : out Rows;
      Last          : out Natural)
   with
     Pre  =>
       Fits (Info)
       and then Valid_Input (Old, New_Text, A, B, S)
       and then Ordered (S, H)
       and then (Info.Kind = Text_Change or else H'Length = 0)
       and then Output'First = 1
       and then Output'Length = 4 + Budget (S, H, H'Length),
     Post =>
       Last <= Output'Length
       and then Same
                  (Output (1 .. Last),
                   File_Model (Info, Old, New_Text, A, B, S, H, H'Length));

   function Capacity (S : Script; H : Hunks) return Natural
   with
     Pre  =>
       S'First = 1
       and then S'Length <= 2 * Review_Text.Max_Input
       and then Ordered (S, H),
     Post => Capacity'Result = 4 + Budget (S, H, H'Length);

   --  Discard only the trailing LFs, including the one added by git log.
   function Message_End (Message : String) return Natural
   with
     Pre  =>
       Message'First = 1 and then Message'Length <= Review_Text.Max_Input,
     Post =>
       Message_End'Result <= Message'Length
       and then (Message_End'Result = 0
                 or else Message (Message_End'Result) /= ASCII.LF)
       and then (for all I in Message_End'Result + 1 .. Message'Last =>
                   Message (I) = ASCII.LF);

   function Message_Row
     (Message : String; Ends : Text_Lines.Boundaries; I : Positive) return Row
   is (declare
         First : constant Positive := Ends (I - 1) + 1;
         Last  : constant Positive := Ends (I);
         Stop  : constant Natural :=
           (if Message (Last) = ASCII.LF then Last - 1 else Last);
       begin
         Row'
           (Text     => To_Unbounded_String (Safe (Message (First .. Stop))),
            Metadata => I = 1,
            others   => <>))
   with Pre => Indexed (Message, Ends) and then I <= Ends'Last;

   Empty_Row : constant Row :=
     (Text => To_Unbounded_String (""), others => <>);

   function Prepared (Files : Changes) return Boolean
   is (Files'First = 1
       and then (for all F of Files =>
                   F.Items /= null
                   and then F.Items'First = 1
                   and then F.Last <= F.Items'Length))
   with Ghost;

   function Count_Rows (Files : Changes; N : Natural) return Long_Long_Integer
   is (if N = 0
       then 0
       else Count_Rows (Files, N - 1) + Long_Long_Integer (Files (N).Last))
   with
     Ghost,
     Pre                => Prepared (Files) and then N <= Files'Length,
     Post               =>
       Count_Rows'Result
       in 0 .. Long_Long_Integer (N) * Long_Long_Integer (Natural'Last),
     Subprogram_Variant => (Decreases => N);

   function Size (Files : Changes) return Long_Long_Integer
   with
     Pre  => Prepared (Files),
     Post =>
       Size'Result = Count_Rows (Files, Files'Length)
       and then (for all I in 0 .. Files'Length =>
                   Count_Rows (Files, I) <= Size'Result);

   function Room (Prefix_Length : Natural; Files : Changes) return Boolean
   is (Prepared (Files)
       and then (for all I in 0 .. Files'Length =>
                   Count_Rows (Files, I) <= Count_Rows (Files, Files'Length))
       and then Long_Long_Integer (Prefix_Length)
                + Count_Rows (Files, Files'Length)
                < Long_Long_Integer (Natural'Last))
   with Ghost;

   --  The complete document is the message followed by each file once,
   --  in input order. Only the used part of each file's buffer is visible.
   function Document_Model
     (Message : Rows; Files : Changes; N : Natural) return Rows
   is (if N = 0
       then Message
       else
         Document_Model (Message, Files, N - 1)
         & Files (N).Items (1 .. Files (N).Last))
   with
     Ghost,
     Pre                =>
       Message'First = 1
       and then Message'Last = Message'Length
       and then Room (Message'Length, Files)
       and then N <= Files'Length,
     Post               =>
       Document_Model'Result'First = 1
       and then Long_Long_Integer (Document_Model'Result'Length)
                = Long_Long_Integer (Message'Length) + Count_Rows (Files, N),
     Subprogram_Variant => (Decreases => N);

   Max_Bytes : constant := 64 * 1024 * 1024;
   --  The pager's byte buffer is precisely the concatenation of the first
   --  N rows, each followed by one LF, including empty rows.
   function Byte_Count (Items : Rows; N : Natural) return Long_Long_Integer
   is (if N = 0
       then 0
       else
         Byte_Count (Items, N - 1)
         + Long_Long_Integer (Length (Items (N).Text))
         + 1)
   with
     Ghost,
     Pre                => Items'First = 1 and then N <= Items'Length,
     Post               =>
       Byte_Count'Result
       in 0 .. Long_Long_Integer (N) * (Long_Long_Integer (Natural'Last) + 1),
     Subprogram_Variant => (Decreases => N);

   function Byte_Model (Items : Rows; N : Natural) return String
   is (if N = 0
       then ""
       else Byte_Model (Items, N - 1) & To_String (Items (N).Text) & ASCII.LF)
   with
     Ghost,
     Pre                =>
       Items'First = 1
       and then N <= Items'Length
       and then Byte_Count (Items, N) <= Max_Bytes,
     Post               =>
       Byte_Model'Result'First = 1
       and then Long_Long_Integer (Byte_Model'Result'Length)
                = Byte_Count (Items, N),
     Subprogram_Variant => (Decreases => N);

   --  Ends and Prefix are caller-owned workspace. On return they witness
   --  the line partition and exact escaped message at the head of Output.
   --  A short byte buffer is possible only at the document size limit.
   procedure Assemble
     (Message        : String;
      Files          : Changes;
      Ends           : out Text_Lines.Boundaries;
      Prefix, Output : out Rows;
      Bytes          : out Unbounded_String;
      Written        : out Natural)
   with
     Pre  =>
       Message'First = 1
       and then Message'Length <= Review_Text.Max_Input
       and then Ends'First = 0
       and then Ends'Last
                = Text_Lines.Line_Count
                    (Message (Message'First .. Message_End (Message)))
       and then Ends'Last <= Message'Length
       and then Prefix'First = 1
       and then Prefix'Last = (if Ends'Last = 0 then 0 else Ends'Last + 1)
       and then Room (Prefix'Length, Files)
       and then Output'First = 1
       and then Long_Long_Integer (Output'Last)
                = Long_Long_Integer (Prefix'Length)
                  + Count_Rows (Files, Files'Length),
     Post =>
       Text_Lines.Frames
         (Message (Message'First .. Message_End (Message)), Ends)
       and then Indexed (Message, Ends)
       and then (for all I in 1 .. Ends'Last =>
                   Prefix (I) = Message_Row (Message, Ends, I))
       and then (if Ends'Last > 0 then Prefix (Prefix'Last) = Empty_Row)
       and then Same (Output, Document_Model (Prefix, Files, Files'Length))
       and then Written <= Output'Length
       and then Length (Bytes) <= Max_Bytes
       and then Byte_Count (Output, Written) <= Max_Bytes
       and then To_String (Bytes) = Byte_Model (Output, Written)
       and then (if Written < Output'Length
                 then
                   Length (Output (Written + 1).Text)
                   >= Max_Bytes - Length (Bytes));
end Review_Assembly;
