--  Tui.Pager.Render — draw the viewport's content into a surface.
--
--  Pure: reads the content (a Tui.Text line index over a byte buffer) and the
--  viewport, and fills a Tui.Surface. No I/O. Rendering is data, not effect — a
--  host blits the surface afterwards. All SPARK, proved free of run-time errors.
--
--  What it does, per visible row:
--    * blanks the row, then draws the corresponding content line;
--    * decodes UTF-8 to code points and uses Tui.Width for column advance, so
--      CJK / wide glyphs take two cells and combining marks take none;
--    * expands tabs to the next tab stop;
--    * applies horizontal scroll (View.Left) and truncates at the surface width.
--
--  v1 simplifications (documented, revisitable):
--    * long lines are TRUNCATED, not wrapped (wrap is a future layout mode);
--    * control characters other than TAB, and zero-width/combining marks, are
--      not drawn (they advance nothing) rather than shown in caret notation;
--    * a wide glyph straddling the left scroll edge is skipped, and one
--      straddling the right edge keeps its head cell — minor edge effects.
--
--  The viewport's Height/Width are NOT consulted here: the surface's own
--  dimensions are the drawing region. Only View.Top and View.Left are used.

with Tui.Surface;
with Tui.Pager.Layout;
with Tui.Text;
with Tui.Pager.View;

package Tui.Pager.Render
  with SPARK_Mode => On
is
   use type Tui.Surface.Cell;
   function Expected
     (Content : Tui.Text.Buffer;
      Index   : Tui.Text.Index;
      V       : Tui.Pager.View.Viewport;
      R       : Tui.Surface.Row_Index;
      C       : Tui.Surface.Col_Index;
      Tab     : Tab_Width) return Tui.Surface.Cell
   is (if V.Top + Natural (R) - 1 > Tui.Text.Line_Count (Index)
       then Tui.Surface.Blank_Cell
       else
         Tui.Pager.Layout.Pixel
           (Content
              (Tui.Text.Line_Span (Index, V.Top + Natural (R) - 1).Start
               .. Tui.Text.Line_Span (Index, V.Top + Natural (R) - 1).Start
                  + Tui.Text.Line_Span (Index, V.Top + Natural (R) - 1).Length
                  - 1),
            Tui.Text.Line_Span (Index, V.Top + Natural (R) - 1).Start,
            0,
            V.Left + Natural (C) - 1,
            Tab))
   with
     Ghost,
     Pre  =>
       Content'First = 1
       and then Content'Last >= Tui.Text.Scanned_Bytes (Index),
     Post => not Expected'Result.Attributes.Inverse;

   procedure Draw
     (Target  : in out Tui.Surface.Surface;
      Content : Tui.Text.Buffer;
      Index   : Tui.Text.Index;
      V       : Tui.Pager.View.Viewport;
      Tab     : Tui.Pager.Tab_Width := Tui.Pager.Default_Tab_Width)
   with
     Global => null,
     Pre    =>
       Content'First = 1
       and then Content'Last >= Tui.Text.Scanned_Bytes (Index),
     --  Drawing paints text, never a selection: every cell it writes is
     --  plain, and it writes every cell. A host's highlight therefore
     --  starts from a surface with no inverse video on it, which is what
     --  lets "one row is highlighted" be a property of the host's own
     --  single call rather than an assumption about what drawing left
     --  behind.
     Post   =>
       Tui.Surface.No_Inverse (Target)
       and then (for all R in Tui.Surface.Row_Index range 1 .. Target.Rows =>
                   (for all C in
                      Tui.Surface.Col_Index range 1 .. Target.Cols =>
                      Tui.Surface.Get (Target, R, C)
                      = Expected (Content, Index, V, R, C, Tab)));

end Tui.Pager.Render;
