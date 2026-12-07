with Tui.Surface; use Tui.Surface;
with Source_Syntax.Lexing;

package Review_Style
  with SPARK_Mode, Always_Terminates
is
   type Theme is (Dark, Light);
   type Polarity is (Context, Added, Removed);
   function RGB (R, G, B : Component) return Color
   is ((Kind => Tui.Surface.RGB, R => R, G => G, B => B));
   function Foreground
     (Kind : Source_Syntax.Lexing.Token_Kind; Scheme : Theme) return Color
   is (if Scheme = Dark
       then
         (case Kind is
            when Source_Syntax.Lexing.Keyword => RGB (204, 153, 255),
            when Source_Syntax.Lexing.Number  => RGB (100, 200, 220),
            when Source_Syntax.Lexing.Quoted  => RGB (195, 225, 150),
            when Source_Syntax.Lexing.Comment => RGB (145, 155, 165),
            when Source_Syntax.Lexing.Normal  => RGB (230, 230, 235))
       else
         (case Kind is
            when Source_Syntax.Lexing.Keyword => RGB (110, 40, 150),
            when Source_Syntax.Lexing.Number  => RGB (0, 100, 150),
            when Source_Syntax.Lexing.Quoted  => RGB (110, 75, 15),
            when Source_Syntax.Lexing.Comment => RGB (85, 110, 85),
            when Source_Syntax.Lexing.Normal  => RGB (40, 40, 45)));
   function Background (Kind : Polarity; Scheme : Theme) return Color
   is (if Scheme = Dark
       then
         (case Kind is
            when Context => RGB (24, 24, 28),
            when Added   => RGB (35, 65, 42),
            when Removed => RGB (74, 38, 40))
       else
         (case Kind is
            when Context => RGB (255, 255, 255),
            when Added   => RGB (230, 255, 236),
            when Removed => RGB (255, 235, 233)));

   procedure Paint_Row
     (S : in out Tui.Surface.Surface; R : Row_Index; Fg, Bg : Color)
   with
     Pre  => R <= S.Rows,
     Post =>
       (for all RR in Row_Index range 1 .. S.Rows =>
          (for all C in Col_Index range 1 .. S.Cols =>
             Get (S, RR, C).Glyph = Get (S'Old, RR, C).Glyph
             and then Get (S, RR, C).Attributes = Get (S'Old, RR, C).Attributes
             and then (if RR = R
                       then
                         Get (S, RR, C).Foreground = Fg
                         and then Get (S, RR, C).Background = Bg
                       else Get (S, RR, C) = Get (S'Old, RR, C))));
   procedure Foreground_Span
     (S     : in out Tui.Surface.Surface;
      R     : Row_Index;
      First : Positive;
      Last  : Natural;
      Fg    : Color)
   with
     Pre  =>
       R <= S.Rows
       and then First <= Natural (S.Cols) + 1
       and then Last <= Natural (S.Cols),
     Post =>
       (for all RR in Row_Index range 1 .. S.Rows =>
          (for all C in Col_Index range 1 .. S.Cols =>
             (if RR = R and then Natural (C) in First .. Last
              then
                Get (S, RR, C)
                = (Get (S'Old, RR, C) with delta Foreground => Fg)
              else Get (S, RR, C) = Get (S'Old, RR, C))));
end Review_Style;
