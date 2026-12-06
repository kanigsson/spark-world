with Unified_Rules;  use Unified_Rules;
with Unified_Rows;   use Unified_Rows;
with Unified_Syntax; use Unified_Syntax;

package Unified_Inversion
  with SPARK_Mode, Pure, Always_Terminates, Ghost
is
   function Whole_Line (Line : String) return Boolean
   is (Line'Length > 0
       and then (for all I in Line'First .. Line'Last - 1 =>
                   Line (I) /= ASCII.LF));

   procedure Find_End (Text : String; Before, Last : Natural)
   with
     Pre  =>
       Text'First = 1
       and then Text'Length <= Max_Input
       and then Before < Last
       and then Last <= Text'Length
       and then (Text (Last) = ASCII.LF or Last = Text'Last)
       and then (for all J in Before + 1 .. Last - 1 => Text (J) /= ASCII.LF),
     Post => End_Of_Line (Text, Before) = Last;

   procedure Terminal (Old, Patch : String; S : Cursor)
   with
     Pre  =>
       Supported (Old, Patch, S)
       and then S.Source = Old'Length
       and then S.Patch = Patch'Length
       and then S.Gap = 0
       and then S.Old_Left = 0
       and then S.New_Left = 0,
     Post => Step (Old, Patch, S).Kind = Finish;

   procedure Open_File (Old, Patch : String; E, F : Positive)
   with
     Pre  =>
       Supported (Old, Patch, Start)
       and then E in 6 .. Max_Input
       and then F > E + 5
       and then F < Patch'Length
       and then Starts (Patch, 0, "--- ")
       and then Starts (Patch, E, "+++ ")
       and then End_Of_Line (Patch, 0) = E
       and then End_Of_Line (Patch, E) = F
       and then Patch (E) = ASCII.LF
       and then Patch (F) = ASCII.LF,
     Post =>
       Step (Old, Patch, Start)
       = (Consume, (Start with delta Patch => F), 1, 0);

   function Following
     (S                       : Cursor;
      Prefix                  : Tag;
      Next_Source, Next_Patch : Offset;
      Marked                  : Boolean) return Cursor
   is ((S
        with delta
          Source    => Next_Source,
          Patch     => Next_Patch,
          Old_Lines => S.Old_Lines + Boolean'Pos (Prefix /= '+'),
          New_Lines => S.New_Lines + Boolean'Pos (Prefix /= '-'),
          Old_Left  => S.Old_Left - Boolean'Pos (Prefix /= '+'),
          New_Left  => S.New_Left - Boolean'Pos (Prefix /= '-'),
          Sealed    => (if Prefix /= '-' then Marked else S.Sealed)))
   with
     Pre =>
       S.Old_Lines < Total'Last
       and then S.New_Lines < Total'Last
       and then (Prefix = '+' or S.Old_Left > 0)
       and then (Prefix = '-' or S.New_Left > 0);

   procedure Body_Step
     (Old, Patch, Line        : String;
      S                       : Cursor;
      Prefix                  : Tag;
      Next_Source, Next_Patch : Offset)
   with
     Pre  =>
       Supported (Old, Patch, S)
       and then S.Patch > 0
       and then S.Gap = 0
       and then S.Old_Lines < Total'Last
       and then S.New_Lines < Total'Last
       and then Line'Length <= Max_File
       and then Whole_Line (Line)
       and then (if Prefix /= '+'
                 then
                   S.Old_Left > 0
                   and then S.Source < Old'Length
                   and then Next_Source = End_Of_Line (Old, S.Source)
                   and then Old (S.Source + 1 .. Next_Source) = Line
                 else Next_Source = S.Source)
       and then (Prefix = '-' or else (S.New_Left > 0 and then not S.Sealed))
       and then Next_Patch in S.Patch + 1 .. Patch'Length
       and then Patch (S.Patch + 1 .. Next_Patch) = Record_Image (Prefix, Line)
       and then (Next_Patch = Patch'Length
                 or else Patch (Next_Patch + 1) /= '\'),
     Post =>
       Step (Old, Patch, S)
       = (if Prefix = '-'
          then
            (Consume,
             Following (S, Prefix, Next_Source, Next_Patch, Incomplete (Line)),
             1,
             0)
          else
            (Copy_Patch,
             Following (S, Prefix, Next_Source, Next_Patch, Incomplete (Line)),
             S.Patch + 2,
             S.Patch + 1 + Line'Length))
       and then Patch (S.Patch + 2 .. S.Patch + 1 + Line'Length) = Line;

   procedure Range_Step
     (Old, Patch : String; S : Cursor; A, B : Span; Last : Offset)
   with
     Pre  =>
       Supported (Old, Patch, S)
       and then S.Patch > 0
       and then S.Gap = 0
       and then S.Old_Left = 0
       and then S.New_Left = 0
       and then Printable (A)
       and then Printable (B)
       and then (A.Count > 0 or B.Count > 0)
       and then A.Before >= S.Old_Lines
       and then B.Before >= S.New_Lines
       and then A.Before - S.Old_Lines = B.Before - S.New_Lines
       and then Last in S.Patch + 1 .. Patch'Length
       and then Patch (S.Patch + 1 .. Last - 1) = Image (A, B)
       and then Patch (Last) = ASCII.LF,
     Post =>
       Step (Old, Patch, S)
       = (Consume,
          (S
           with delta
             Patch    => Last,
             Gap      => A.Before - S.Old_Lines,
             Old_Left => A.Count,
             New_Left => B.Count),
          1,
          0);
end Unified_Inversion;
