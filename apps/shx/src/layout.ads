with Editing; use Editing;
with History; use History;
with Tui.UTF8;
with Tui.Width;

package Layout
  with SPARK_Mode, Always_Terminates
is
   subtype Width_Count is Positive range 1 .. 4;
   function Width (C : Wide_Wide_Character; X : Natural) return Width_Count
   is (if C = HT
       then 4 - X mod 4
       else Integer'Max (1, Tui.Width.Char_Width (Tui.UTF8.Normalized (C))));
   function Visible (C : Wide_Wide_Character) return Wide_Wide_Character
   is (if C in LF | HT
       then ' '
       elsif Tui.Width.Char_Width (Tui.UTF8.Normalized (C)) = 0
       then Wide_Wide_Character'Val (16#FFFD#)
       else Wide_Wide_Character'Val (Tui.UTF8.Normalized (C)));

   --  Logical and screen coordinates each cover every scalar and EOF.
   --  Span zero keeps logical lines intact, including horizontal scrolling.
   subtype Extent is Positive range 1 .. 4096;
   subtype Wrap_Width is Natural range 0 .. Extent'Last;
   subtype Column is Natural range 0 .. 4 * Max;
   type Point is record
      Line : Position := 1;
      X    : Column := 0;
   end record;
   type Locations is array (Position) of Point;
   type Maps is record
      Logical, Visual : Locations;
   end record;

   --  Look ahead only at a word boundary. Each recursive step consumes
   --  at least one available cell, even for a single enormous word.
   function Fits (D : Document; I : Position; Room : Wrap_Width) return Boolean
   is (I > D.N
       or else Element (D.B, I) in ' ' | HT | LF
       or else (declare
                  W : constant Width_Count := Width (Element (D.B, I), 0);
                begin
                  W <= Room and then Fits (D, I + 1, Room - W)))
   with Subprogram_Variant => (Decreases => Room);

   function Next
     (D : Document; I : Position; P : Point; Span : Wrap_Width) return Point
   is (declare
         C         : constant Wide_Wide_Character := Element (D.B, I);
         X         : constant Column := P.X + Width (C, P.X);
         Following : constant Wide_Wide_Character :=
           (if I < D.N then Element (D.B, I + 1) else LF);
       begin
         (if C = LF
            or else (Span > 0
                     and then (X + Width (Following, X) > Span
                               or else (C in ' ' | HT
                                        and then not Fits
                                                       (D, I + 1, Span - X))))
          then (P.Line + 1, 0)
          else (P.Line, X)))
   with
     Pre  => I <= D.N and P.Line <= I and P.X <= 4 * (I - 1),
     Post =>
       Next'Result.Line <= I + 1
       and Next'Result.X <= 4 * I
       and (if Span > 0 then Next'Result.X < Span);

   function Indexed
     (D : Document; L : Locations; Span : Wrap_Width) return Boolean
   is (L (1) = (1, 0)
       and then (for all I in 1 .. D.N =>
                   L (I).Line <= I
                   and then L (I).X <= 4 * (I - 1)
                   and then L (I + 1) = Next (D, I, L (I), Span))
       and then (if Span > 0
                 then (for all I in 1 .. D.N + 1 => L (I).X < Span)));
   procedure Build (D : Document; L : in out Locations; Span : Wrap_Width)
   with Post => (Static => Indexed (D, L, Span));

   function Before (P : Point; Line, X : Natural) return Boolean
   is (P.Line < Line or (P.Line = Line and P.X <= X));
   --  On the indexed sequence the two adjacent bounds identify exactly
   --  the scalar covering X, or the newline/EOF preceding empty space.
   function Locate
     (L : Locations; N : Length; Line : Positive; X : Natural) return Position
   with
     Pre  => L (1) = (1, 0),
     Post =>
       Locate'Result <= N + 1
       and then Before (L (Locate'Result), Line, X)
       and then (Locate'Result > N
                 or else not Before (L (Locate'Result + 1), Line, X));

   --  Goal is the position that established the preferred display column.
   --  Looking it up again also handles a terminal resize between motions.
   function Vertical
     (L          : Locations;
      N          : Length;
      Head, Goal : Position;
      How        : Motion;
      Count      : Length) return Position
   is (declare
         Row    : constant Position := L (Head).Line;
         Target : constant Position :=
           (if How = Up
            then Integer'Max (1, Row - Count)
            else Integer'Min (L (N + 1).Line, Row + Count));
       begin
         (if Row = Target then Head else Locate (L, N, Target, L (Goal).X)))
   with
     Pre  =>
       L (1) = (1, 0) and Head <= N + 1 and Goal <= N + 1 and How in Up | Down,
     Post => Vertical'Result <= N + 1;

   type Window is record
      Top  : Position := 1;
      Skip : Column := 0;
   end record;
   function Decimal (I : Natural) return Wide_Wide_String
   is (if I < 10
       then [1 => Wide_Wide_Character'Val (48 + I)]
       else Decimal (I / 10) & Wide_Wide_Character'Val (48 + I mod 10))
   with
     Subprogram_Variant => (Decreases => I),
     Post               =>
       Decimal'Result'First = 1
       and Decimal'Result'Length in 1 .. 10
       and (if I < 1_000_000 then Decimal'Result'Length <= 6)
       and (if I < 100_000 then Decimal'Result'Length <= 5)
       and (if I < 10_000 then Decimal'Result'Length <= 4)
       and (if I < 1_000 then Decimal'Result'Length <= 3)
       and (if I < 100 then Decimal'Result'Length <= 2)
       and (if I < 10 then Decimal'Result'Length = 1)
       and (if I < 10_000_000 then Decimal'Result'Length <= 7)
       and (if I < 100_000_000 then Decimal'Result'Length <= 8)
       and (if I < 1_000_000_000 then Decimal'Result'Length <= 9);
   type Options is record
      Wrap, Numbers : Boolean := True;
   end record;
   function Margin
     (Total : Position; Cols : Extent; Settings : Options) return Natural
   is (if Settings.Numbers and Cols >= 20
       then Decimal (Total)'Length + 2
       else 0)
   with Post => Margin'Result < Cols;
   function Span_For
     (Total : Position; Cols : Extent; Settings : Options) return Wrap_Width
   is (if Settings.Wrap then Cols - Margin (Total, Cols, Settings) else 0);

   function Arranged
     (D : Document; L : Maps; Cols : Extent; Settings : Options) return Boolean
   is (Indexed (D, L.Logical, 0)
       and then Indexed
                  (D,
                   L.Visual,
                   Span_For (L.Logical (D.N + 1).Line, Cols, Settings)));
   procedure Arrange
     (D : Document; L : in out Maps; Cols : Extent; Settings : Options)
   with Post => (Static => Arranged (D, L, Cols, Settings));

   --  Two rows are reserved for the mode line and prompt. Keep movement
   --  possible even when the terminal is too short to show any text.
   function Page_Height (Rows : Extent) return Extent
   is (Integer'Max (1, Rows - 2));

   --  At an edge leave about a third of a page of context on e-ink.
   --  Keep an explicitly positioned row in place, even near EOF.
   function Follow_Top
     (First, Cursor : Position; H : Extent; E_Ink : Boolean) return Position
   is (if Cursor < First
       then Integer'Max (1, Cursor - (if E_Ink then H - 1 - H / 3 else 0))
       elsif Cursor >= First + H
       then Cursor - (if E_Ink then H / 3 else H - 1)
       else First)
   with
     Post =>
       Cursor in Follow_Top'Result .. Follow_Top'Result + H - 1
       and (if Cursor in First .. First + H - 1
            then Follow_Top'Result = First);

   function Follow
     (Old : Window; Cursor : Point; Rows, Span : Extent; Wrap, E_Ink : Boolean)
      return Window
   is ((Top  => Follow_Top (Old.Top, Cursor.Line, Page_Height (Rows), E_Ink),
        Skip =>
          (if Wrap
           then 0
           elsif Cursor.X < Old.Skip
           then Cursor.X
           elsif Cursor.X + 2 > Old.Skip + Span
           then Integer'Min (Cursor.X, Cursor.X + 2 - Span)
           else Old.Skip)))
   with
     Pre  => (if Wrap then Cursor.X < Span),
     Post =>
       (if Rows > 2
        then Cursor.Line in Follow'Result.Top .. Follow'Result.Top + Rows - 3)
       and Cursor.X in Follow'Result.Skip .. Follow'Result.Skip + Span - 1
       and (if Wrap then Follow'Result.Skip = 0)
       and (if not Wrap and Span >= 2
            then Cursor.X + 1 < Follow'Result.Skip + Span);
end Layout;
