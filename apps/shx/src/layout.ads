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

   --  One display location per scalar plus a virtual EOF cell. The next
   --  location is defined by the preceding scalar, including tabs and LF.
   subtype Column is Natural range 0 .. 4 * Max;
   type Point is record
      Line : Position := 1;
      X    : Column := 0;
   end record;
   type Locations is array (Position) of Point;
   function Next (P : Point; C : Wide_Wide_Character) return Point
   is (if C = LF then (P.Line + 1, 0) else (P.Line, P.X + Width (C, P.X)))
   with Pre => P.Line <= Max and P.X <= 4 * (Max - 1);
   function Indexed (D : Document; L : Locations) return Boolean
   is (L (1) = (1, 0)
       and then (for all I in 1 .. D.N =>
                   L (I).Line <= I
                   and then L (I).X <= 4 * (I - 1)
                   and then L (I + 1) = Next (L (I), Element (D.B, I))));
   procedure Build (D : Document; L : in out Locations)
   with Post => Indexed (D, L);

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

   subtype Extent is Positive range 1 .. 4096;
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
   function Margin (Total : Position; Cols : Extent) return Natural
   is (if Cols >= 20 then Decimal (Total)'Length + 2 else 0)
   with Post => Margin'Result < Cols;
   --  Two rows are reserved for the mode line and prompt. Keep movement
   --  possible even when the terminal is too short to show any text.
   function Page_Height (Rows : Extent) return Extent
   is (Integer'Max (1, Rows - 2));

   function Follow
     (Old : Window; Cursor : Point; Total : Position; Rows, Span : Extent)
      return Window
   is (declare
         Height   : constant Extent := Page_Height (Rows);
         Last_Top : constant Position := Integer'Max (1, Total - Height + 1);
       begin
         (Top  =>
            Integer'Max
              (Cursor.Line - Height + 1,
               Integer'Min (Cursor.Line, Integer'Min (Last_Top, Old.Top))),
          Skip =>
            (if Cursor.X < Old.Skip
             then Cursor.X
             elsif Cursor.X + 2 > Old.Skip + Span
             then Integer'Min (Cursor.X, Cursor.X + 2 - Span)
             else Old.Skip)))
   with
     Post =>
       (if Rows > 2
        then Cursor.Line in Follow'Result.Top .. Follow'Result.Top + Rows - 3)
       and (if Cursor.Line <= Total
            then
              Follow'Result.Top
              <= Integer'Max (1, Total - Page_Height (Rows) + 1))
       and Cursor.X in Follow'Result.Skip .. Follow'Result.Skip + Span - 1
       and (if Span >= 2 then Cursor.X + 1 < Follow'Result.Skip + Span);
end Layout;
