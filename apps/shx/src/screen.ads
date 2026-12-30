with Tui.Surface; use Tui.Surface;
with Editing;     use Editing;
with History;     use History;
with Keymap;      use Keymap;
with Editor;
with Layout;      use Layout;

package Screen
  with SPARK_Mode, Always_Terminates
is
   --  The lexical classification is supplied by the highlighter, already
   --  mapped to scalar positions. All placement and overlays live here.
   type Palette_Map is array (1 .. Max) of Color;
   function Ink (Index : Component) return Color
   is ((Palette, Index));
   type Display is record
      C                      : Editor.Controls;
      Dirty, Changed, Failed : Boolean;
      Register_Length        : Length;
   end record;

   function Message (Info : Notice; N : Length) return Wide_Wide_String
   is (case Info is
         when Quiet        => "",
         when Full         => "Buffer full",
         when Too_Long     => "Paste too large",
         when No_History   => "No more history",
         when No_Match     => "No match",
         when Yanked       => "Yanked " & Decimal (N),
         when Unsaved      => "Unsaved changes: :w to save or :q! to discard",
         when No_Wrap      => "Soft wrapping disabled",
         when No_Number    => "Line numbers hidden",
         when Enable_Eink  => "E-ink mode enabled",
         when Disable_Eink => "E-ink mode disabled",
         when Help         =>
           "Commands: :w  :q  :wq  :q!  :stash  :nowrap  :nonumber  :eink  :noeink",
         when Written      => "Written",
         when Recovered    => "Recovered. Undo with u, save with :w",
         when Write_Error  => "write failed, file unchanged",
         when Conflict     => "file changed on disk, save refused",
         when Draft_Error  => "Recovery operation failed",
         when Exhausted    => "Revision limit reached")
   with Post => Message'Result'Length <= 80;

   function Footer (V : Display) return Wide_Wide_String
   is ((if V.Failed or V.C.Info = Draft_Error then "RECOVERY FAILED  " else "")
       & (case V.C.Input.Current is
            when Recovering   =>
              (if V.Changed then "Disk changed! " else "")
              & "Recovery: [r] restore  [d] discard  [q] quit",
            when Command_Line => ":" & Editor.Value (V.C.Prompt) & "_",
            when Searching    => "/" & Editor.Value (V.C.Prompt) & "_",
            when others       =>
              (if V.C.Input.Count = 0
               then ""
               else " " & Decimal (V.C.Input.Count))
              & (case V.C.Input.Waiting is
                   when Go        => "g",
                   when View      => "z",
                   when Replacing => "r",
                   when None      => Message (V.C.Info, V.Register_Length))))
   with
     Post => Footer'Result'Length <= 300 and Footer'Result'Last < Integer'Last;

   --  Reserve six digits for a line and seven for a display column,
   --  the maxima for this buffer. Neither carries the filename with it
   --  when crossing a power of ten.
   function Coordinates (Cursor : Point) return Wide_Wide_String
   is (declare
         Row : constant Wide_Wide_String := Decimal (Cursor.Line);
         Col : constant Wide_Wide_String := Decimal (Cursor.X + 1);
       begin
         (Wide_Wide_String'(1 .. 6 - Row'Length => ' ')
          & Row
          & ":"
          & Col
          & Wide_Wide_String'(1 .. 7 - Col'Length => ' ')))
   with Post => Coordinates'Result'Length = 14;

   function Header
     (V : Display; Cursor : Point; Name : Wide_Wide_String)
      return Wide_Wide_String
   is (" "
       & Coordinates (Cursor)
       & (if V.Dirty then " [+] " else "     ")
       & Name)
   with
     Pre  => Name'Length <= 4096,
     Post =>
       Header'Result'Length = 20 + Name'Length
       and Header'Result'Last < Integer'Last;

   --  Skip one scalar at a time, returning a blank for continuations.
   function Label
     (Msg : Wide_Wide_String; X : Natural; From : Natural := 0)
      return Wide_Wide_Character
   is (if Msg'Length = 0
       then ' '
       elsif X = From
       then Visible (Msg (Msg'First))
       elsif X < From + Width (Msg (Msg'First), From)
       then ' '
       else
         Label
           (Msg (Msg'First + 1 .. Msg'Last),
            X,
            From + Width (Msg (Msg'First), From)))
   with
     Pre                => X <= 4096 and From <= X and Msg'Last < Integer'Last,
     Subprogram_Variant => (Decreases => Msg'Length);

   Modes : constant array (Mode) of Wide_Wide_String (1 .. 8) :=
     [" NORMAL ", " SELECT ", " INSERT ", " COMMAND", " SEARCH ", " RECOVER"];

   --  Express emphasis in attributes on e-ink. Both colors then come
   --  from the terminal, including on a light background.
   function Styled
     (Glyph                  : Wide_Wide_Character;
      E_Ink                  : Boolean;
      Foreground, Background : Color;
      Emphasis               : Style) return Cell
   is (if E_Ink
       then (Glyph, Default_Color, Default_Color, Emphasis)
       else (Glyph, Foreground, Background, Plain));

   function Body_Cell
     (D              : Document;
      L              : Locations;
      Colors         : Palette_Map;
      M              : Mode;
      E_Ink          : Boolean;
      Line, X, Limit : Positive) return Cell
   is (declare
         Col      : constant Natural := X - 1;
         P        : constant Position := Locate (L, D.N, Line, Col);
         C        : constant Wide_Wide_Character :=
           (if P > D.N then LF else Element (D.B, P));
         Stop     : constant Positive := L (P).X + Width (C, L (P).X);
         Selected : constant Boolean := P in First (D.S) .. Last (D.S);
       begin
         (if L (P).Line /= Line or Col >= Stop
          then Blank_Cell
          else
            Styled
              (Glyph      =>
                 (if Col = L (P).X and Stop <= Limit
                  then Visible (C)
                  else ' '),
               E_Ink      => E_Ink,
               Foreground =>
                 (if P = D.S.Head
                  then Ink (234)
                  elsif Selected
                  then Ink (231)
                  elsif P <= D.N
                  then Colors (P)
                  else Default_Color),
               Background =>
                 (if P = D.S.Head
                  then Ink (if M = Inserting then 150 else 222)
                  elsif Selected
                  then Ink (60)
                  else Default_Color),
               Emphasis   =>
                 (Inverse   => P = D.S.Head,
                  Underline => Selected and P /= D.S.Head,
                  Bold      =>
                    (if P = D.S.Head
                     then M = Inserting
                     else P <= D.N and then Colors (P) /= Default_Color),
                  Italic    => False))))
   with Pre => L (1) = (1, 0);

   function Gutter_Cell
     (Line : Positive; Cursor : Point; Col, Gutter : Positive; E_Ink : Boolean)
      return Cell
   is (declare
         Dig : constant Wide_Wide_String := Decimal (Line);
         J   : constant Integer := Col - Gutter + Dig'Length + 1;
       begin
         (if J in Dig'Range
          then
            Styled
              (Dig (J),
               E_Ink,
               Ink (if Line = Cursor.Line then 222 else 244),
               Default_Color,
               (Bold => Line = Cursor.Line, others => False))
          else Blank_Cell))
   with Pre => Col <= Gutter and Gutter <= 20;

   function Row_Label
     (L           : Maps;
      N           : Length;
      Line        : Positive;
      Cursor      : Point;
      Col, Gutter : Positive;
      E_Ink       : Boolean) return Cell
   is (declare
         First : constant Position := Locate (L.Visual, N, Line, 0);
         Start : constant Point := L.Logical (First);
       begin
         (if Start.X = 0
          then Gutter_Cell (Start.Line, Cursor, Col, Gutter, E_Ink)
          else Blank_Cell))
   with Pre => L.Visual (1) = (1, 0) and Col <= Gutter and Gutter <= 20;

   function Pixel
     (D                : Document;
      L                : Maps;
      Colors           : Palette_Map;
      V                : Display;
      View             : Window;
      Rows, Cols, R, J : Extent;
      Title, Status    : Wide_Wide_String) return Cell
   is (declare
         Total  : constant Position := L.Logical (D.N + 1).Line;
         G      : constant Natural := Margin (Total, Cols, V.C.Settings);
         Line   : constant Positive := View.Top + R - 1;
         M      : constant Mode := V.C.Input.Current;
         E_Ink  : constant Boolean := V.C.E_Ink;
         Failed : constant Boolean := V.Failed or V.C.Info = Draft_Error;
       begin
         (if R = Rows and Status'Length = 0
          then Blank_Cell
          elsif R = Rows
          then
            Styled
              (Label (Status, J - 1),
               E_Ink,
               Ink (if Failed then 203 else 252),
               Default_Color,
               (Bold => Failed, others => False))
          elsif R = Rows - 1
          then
            (if J <= 8
             then
               Styled
                 (Modes (M) (J),
                  E_Ink,
                  Ink (234),
                  Ink (if M = Inserting then 150 else 222),
                  (Bold => True, others => False))
             else
               Styled
                 (Label (Title, J - 9), E_Ink, Ink (231), Ink (237), Plain))
          elsif Line > L.Visual (D.N + 1).Line
          then Blank_Cell
          elsif J <= G
          then Row_Label (L, D.N, Line, L.Logical (D.S.Head), J, G, E_Ink)
          else
            Body_Cell
              (D,
               L.Visual,
               Colors,
               M,
               E_Ink,
               Line,
               View.Skip + J - G,
               View.Skip + Cols - G)))
   with
     Pre =>
       L.Visual (1) = (1, 0)
       and Title'Last < Integer'Last
       and Status'Last < Integer'Last;

   procedure Paint
     (Frame  : in out Surface;
      D      : Document;
      L      : Maps;
      Colors : Palette_Map;
      V      : Display;
      View   : in out Window;
      Name   : Wide_Wide_String)
   with
     Pre  =>
       Frame.Rows > 0
       and then Frame.Cols > 0
       and then Name'Length <= 4096
       and then Valid (D)
       and then Arranged (D, L, Natural (Frame.Cols), V.C.Settings),
     Post =>
       (Static =>
          (declare
             Cursor : constant Point := L.Logical (D.S.Head);
             Rows   : constant Extent := Natural (Frame.Rows);
             Cols   : constant Extent := Natural (Frame.Cols);
           begin
             View
             = Follow
                 (View'Old,
                  L.Visual (D.S.Head),
                  Rows,
                  Cols - Margin (L.Logical (D.N + 1).Line, Cols, V.C.Settings),
                  V.C.Settings.Wrap,
                  V.C.E_Ink)
             and then (for all R in 1 .. Frame.Rows =>
                         (for all J in 1 .. Frame.Cols =>
                            Get (Frame, R, J)
                            = Pixel
                                (D,
                                 L,
                                 Colors,
                                 V,
                                 View,
                                 Rows,
                                 Cols,
                                 Natural (R),
                                 Natural (J),
                                 Header (V, Cursor, Name),
                                 Footer (V))))));
end Screen;
