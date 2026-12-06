with Repo_Text; use Repo_Text;

package Repo_Search
  with SPARK_Mode, Pure, Always_Terminates
is
   --  A canonical repository-relative file or directory, compared as bytes.
   function In_Path (Name, Scope : String) return Boolean
   with
     Post =>
       In_Path'Result
       = (Scope'Length > 0
          and then Scope'Length <= Name'Length
          and then (for all I in 0 .. Scope'Length - 1 =>
                      Name (Name'First + I) = Scope (Scope'First + I))
          and then (Scope'Length = Name'Length
                    or else Name (Name'First + Scope'Length) = '/'));

   --  Git supplies line numbers, independently on each side of a comparison.
   type Line_Span is record
      First, Count : Natural;
   end record;
   type Line_Spans is array (Positive range <>) of Line_Span;
   function Includes (Spans : Line_Spans; Line : Positive) return Boolean
   is (for some S of Spans =>
         Line >= S.First and then Line - S.First < S.Count);

   type Cursor is record
      Pos, Beginning : Offset;
      Line           : Positive;
   end record;
   Start : constant Cursor := (0, 0, 1);
   function Valid (Text : String; C : Cursor) return Boolean
   is (C.Pos <= Text'Length
       and then C.Beginning <= C.Pos
       and then C.Line = 1 + Line_Feeds (Text, C.Pos)
       and then (C.Beginning = 0 or else Text (C.Beginning) = ASCII.LF)
       and then (for all J in C.Beginning + 1 .. C.Pos =>
                   Text (J) /= ASCII.LF))
   with Ghost, Pre => Supported (Text);

   --  Independent result-set definition for one file and one side.
   function Eligible
     (Text, Pattern : String; Spans : Line_Spans; Pos : Offset) return Boolean
   is (Matches (Text, Pattern, Pos, Text'Length)
       and then Includes (Spans, 1 + Line_Feeds (Text, Pos)))
   with Ghost, Pre => Supported (Text) and then Pos <= Text'Length;

   function Following (Text : String; C : Cursor) return Cursor
   is (if Text (C.Pos + 1) = ASCII.LF
       then (C.Pos + 1, C.Pos + 1, C.Line + 1)
       else (C.Pos + 1, C.Beginning, C.Line))
   with
     Pre  =>
       Supported (Text) and then Valid (Text, C) and then C.Pos < Text'Length,
     Post =>
       Valid (Text, Following'Result)
       and then Following'Result.Pos = C.Pos + 1;

   --  The first eligible occurrence, with exact coordinates, or EOF.
   function Next
     (Text, Pattern : String; Spans : Line_Spans; From : Cursor) return Cursor
   with
     Pre  =>
       Supported (Text)
       and then Pattern'Length > 0
       and then Valid (Text, From),
     Post =>
       Valid (Text, Next'Result)
       and then Next'Result.Pos >= From.Pos
       and then (if Next'Result.Pos < Text'Length
                 then Eligible (Text, Pattern, Spans, Next'Result.Pos))
       and then (for all J in From.Pos .. Next'Result.Pos - 1 =>
                   not Eligible (Text, Pattern, Spans, J));

   type Results is array (Positive range <>) of Cursor;
   procedure Page
     (Text, Pattern : String;
      Spans         : Line_Spans;
      From          : Cursor;
      Hits          : out Results;
      Used          : out Natural;
      Resume        : out Cursor)
   with
     Pre  =>
       Supported (Text)
       and then Pattern'Length > 0
       and then Valid (Text, From)
       and then Hits'First = 1
       and then Hits'Length in 1 .. Max_Bytes,
     Post =>
       Used <= Hits'Length
       and then Valid (Text, Resume)
       and then (for all I in 1 .. Used =>
                   Valid (Text, Hits (I))
                   and then Hits (I).Pos < Text'Length
                   and then Hits (I)
                            = Next
                                (Text,
                                 Pattern,
                                 Spans,
                                 (if I = 1
                                  then From
                                  else Following (Text, Hits (I - 1)))))
       and then (if Used < Hits'Length
                 then
                   Resume.Pos = Text'Length
                   and then Next
                              (Text,
                               Pattern,
                               Spans,
                               (if Used = 0
                                then From
                                else Following (Text, Hits (Used))))
                              .Pos
                            = Text'Length
                 else Resume = Following (Text, Hits (Used)));
end Repo_Search;
