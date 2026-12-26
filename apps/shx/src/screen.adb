with Ada.Characters.Conversions;
with Editing; use Editing;
with Editor;  use Editor;
with Source_Syntax.Lexing;
with Tui.Text;
with Tui.UTF8;
with Tui.Width;

package body Screen is
   use Tui.Surface;
   package Lex renames Source_Syntax.Lexing;
   Lines           : array (1 .. Max + 1) of Position;
   Offset          : array (1 .. Max) of Positive;
   Bytes           : Tui.Text.Buffer (1 .. 4 * Max);
   Styles          : Lex.Tokens (Bytes'Range);
   Total, Top_Line : Positive := 1;
   Skip            : Natural := 0;
   Cached          : Integer := -1;

   function Ink (Index : Component) return Color
   is ((Palette, Index));
   Colors : constant array (Lex.Token_Kind) of Color :=
     [Lex.Normal  => Default_Color,
      Lex.Keyword => Ink (141),
      Lex.Number  => Ink (215),
      Lex.Quoted  => Ink (150),
      Lex.Comment => Ink (109)];

   --  Build the line and scalar-to-byte maps once per displayed revision.
   procedure Index (Name : String) is
      Size : Natural := 0;
   begin
      Lines (1) := 1;
      Total := 1;
      for I in 1 .. N loop
         Offset (I) := Size + 1;
         if B (I) = LF then
            Total := Total + 1;
            Lines (Total) := I + 1;
         end if;
         if Wide_Wide_Character'Pos (B (I)) < 128 then
            Size := Size + 1;
            Bytes (Size) := Wide_Wide_Character'Pos (B (I));
         else
            for C of Tui.UTF8.Encode (B (I)) loop
               Size := Size + 1;
               Bytes (Size) := Character'Pos (C);
            end loop;
         end if;
      end loop;
      Lex.Highlight
        (Bytes (1 .. Size),
         Source_Syntax.Path_Language (Name),
         Styles (1 .. Size));
      Cached := Revision;
   end Index;

   function Width (C : Wide_Wide_Character; X : Natural) return Positive
   is (if C = HT
       then 4 - X mod 4
       else
         Integer'Max (1, Tui.Width.Char_Width (Wide_Wide_Character'Pos (C))));
   function Visible (C : Wide_Wide_Character) return Wide_Wide_Character
   is (if C in LF | HT
       then ' '
       elsif Tui.Width.Char_Width (Wide_Wide_Character'Pos (C)) = 0
       then Wide_Wide_Character'Val (16#FFFD#)
       else C);
   function Image (I : Positive) return Wide_Wide_String is
      V : constant String := I'Image;
   begin
      return Ada.Characters.Conversions.To_Wide_Wide_String (V (2 .. V'Last));
   end Image;

   procedure Paint
     (Frame : in out Tui.Surface.Surface; Name : String; Failed : Boolean)
   is
      Rows            : constant Natural := Natural (Frame.Rows);
      Cols            : constant Natural := Natural (Frame.Cols);
      Height          : constant Natural := Integer'Max (0, Rows - 2);
      Line            : Positive := 1;
      X, Gutter, Span : Natural;
      Cursor_X        : Natural := 0;

      procedure Label
        (Row, Col : Positive;
         Msg      : Wide_Wide_String;
         FG       : Color;
         BG       : Color := Default_Color)
      is
         K : Natural := Col;
      begin
         if Row > Rows then
            return;
         end if;
         for C of Msg loop
            exit when K > Cols;
            Set
              (Frame,
               Row_Index (Row),
               Col_Index (K),
               (Visible (C), FG, BG, Plain));
            K := K + Width (C, K - 1);
         end loop;
      end Label;

      procedure Render_Line (Row, Number : Positive) is
         I : Position := Lines (Number);
         C : Wide_Wide_Character;
         V : Cell;
         W : Positive;
      begin
         if Gutter > 0 then
            Label
              (Row,
               Gutter - Image (Number)'Length,
               Image (Number),
               Ink (if Number = Line then 222 else 244));
         end if;
         X := 0;
         while X < Skip + Span loop
            C := (if I <= N then B (I) else LF);
            W := Width (C, X);
            V := Blank_Cell;
            if I <= N then
               V.Foreground := Colors (Styles (Offset (I)));
            end if;
            if I = S.Head then
               V.Background := Ink (if Current = Inserting then 150 else 222);
               V.Foreground := Ink (234);
            elsif I in First (S) .. Last (S) then
               V.Background := Ink (60);
               V.Foreground := Ink (231);
            end if;
            for J in X .. X + W - 1 loop
               if J in Skip .. Skip + Span - 1 then
                  V.Glyph :=
                    (if J = X and X + W <= Skip + Span
                     then Visible (C)
                     else ' ');
                  Set
                    (Frame,
                     Row_Index (Row),
                     Col_Index (Gutter + J - Skip + 1),
                     V);
               end if;
            end loop;
            exit when C = LF;
            X := X + W;
            I := I + 1;
         end loop;
      end Render_Line;
      Modes : constant array (Mode) of Wide_Wide_String (1 .. 8) :=
        [" NORMAL ",
         " SELECT ",
         " INSERT ",
         " COMMAND",
         " SEARCH ",
         " RECOVER"];
   begin
      Clear (Frame);
      if Cached /= Revision then
         Index (Name);
      end if;
      while Line < Total and then Lines (Line + 1) <= S.Head loop
         Line := Line + 1;
      end loop;
      Gutter := (if Cols >= 20 then Image (Total)'Length + 2 else 0);
      Span := Cols - Gutter;
      for I in Lines (Line) .. S.Head - 1 loop
         Cursor_X := Cursor_X + Width (B (I), Cursor_X);
      end loop;
      if Line < Top_Line then
         Top_Line := Line;
      elsif Line >= Top_Line + Height then
         Top_Line := Line - Height + 1;
      end if;
      if Cursor_X < Skip then
         Skip := Cursor_X;
      elsif Cursor_X + 2 > Skip + Span then
         Skip := Integer'Min (Cursor_X, Cursor_X + 2 - Span);
      end if;
      for Row in 1 .. Height loop
         exit when Top_Line + Row - 1 > Total;
         Render_Line (Row, Top_Line + Row - 1);
      end loop;
      if Rows >= 2 then
         Label (Rows - 1, 1, [1 .. Cols => ' '], Ink (231), Ink (237));
         Label
           (Rows - 1,
            1,
            Modes (Current),
            Ink (234),
            Ink (if Current = Inserting then 150 else 222));
         Label
           (Rows - 1,
            9,
            (if Modified then " [+] " else " ")
            & Image (Line)
            & ":"
            & Image (Cursor_X + 1)
            & "  "
            & Ada.Characters.Conversions.To_Wide_Wide_String (Name),
            Ink (231),
            Ink (237));
      end if;
      Label
        (Rows,
         1,
         (if Failed then "RECOVERY FAILED  " else "") & Status,
         Ink (if Failed then 203 else 252));
   end Paint;
end Screen;
