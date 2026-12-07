package body Review_Style
  with SPARK_Mode
is
   procedure Paint_Row
     (S : in out Tui.Surface.Surface; R : Row_Index; Fg, Bg : Color) is
   begin
      for C in Col_Index range 1 .. S.Cols loop
         Set
           (S,
            R,
            C,
            (Get (S, R, C) with delta Foreground => Fg, Background => Bg));
         pragma
           Loop_Invariant
             (for all RR in Row_Index range 1 .. S.Rows =>
                (for all CC in Col_Index range 1 .. S.Cols =>
                   Get (S, RR, CC).Glyph = Get (S'Loop_Entry, RR, CC).Glyph
                   and then Get (S, RR, CC).Attributes
                            = Get (S'Loop_Entry, RR, CC).Attributes
                   and then (if RR = R and then CC <= C
                             then
                               Get (S, RR, CC).Foreground = Fg
                               and then Get (S, RR, CC).Background = Bg
                             else
                               Get (S, RR, CC) = Get (S'Loop_Entry, RR, CC))));
      end loop;
   end Paint_Row;
   procedure Foreground_Span
     (S     : in out Tui.Surface.Surface;
      R     : Row_Index;
      First : Positive;
      Last  : Natural;
      Fg    : Color) is
   begin
      for C in First .. Last loop
         Set
           (S,
            R,
            Col_Index (C),
            (Get (S, R, Col_Index (C)) with delta Foreground => Fg));
         pragma
           Loop_Invariant
             (for all RR in Row_Index range 1 .. S.Rows =>
                (for all CC in Col_Index range 1 .. S.Cols =>
                   (if RR = R and then Natural (CC) in First .. C
                    then
                      Get (S, RR, CC)
                      = (Get (S'Loop_Entry, RR, CC)
                         with delta Foreground => Fg)
                    else Get (S, RR, CC) = Get (S'Loop_Entry, RR, CC))));
      end loop;
   end Foreground_Span;
end Review_Style;
