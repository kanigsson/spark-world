--  Tui.Pager.View — the viewport: which slice of the content is on screen.
--
--  Pure arithmetic over a line count and the screen size. Every operation keeps
--  the viewport within the content (you cannot scroll past either end), which is
--  the property this package exists to guarantee. No I/O, no dependencies beyond
--  the line-numbering vocabulary. All SPARK, proved free of run-time errors.

package Tui.Pager.View
  with SPARK_Mode => On
is

   type Viewport is record
      Top    : Line_Number := 1;   --  first visible content line (1-based)
      Left   : Dimension := 0;   --  horizontal scroll, in display columns
      Height : Dimension := 0;   --  visible rows
      Width  : Dimension := 0;   --  visible columns
   end record;

   --  The largest Top that still fills the viewport: the top line of the last
   --  page. Always >= 1 (so an empty or short document pins to the top).
   function Max_Top (Total : Line_Total; Height : Dimension) return Line_Number
   with
     Global => null,
     Post   =>
       (if Height = 0 or else Total <= Height
        then Max_Top'Result = 1
        else Max_Top'Result = Total - Height + 1);

   --  Update the visible size (e.g. on terminal resize) and re-clamp Top so the
   --  view stays within the content.
   procedure Set_Size
     (V : in out Viewport; Height, Width : Dimension; Total : Line_Total)
   with
     Global => null,
     Post   =>
       V.Height = Height
       and then V.Width = Width
       and then V.Top = Natural'Min (V.Top'Old, Max_Top (Total, Height))
       and then V.Left = V.Left'Old;

   procedure Scroll_Down
     (V : in out Viewport; Total : Line_Total; By : Dimension)
   with
     Global => null,
     Post   =>
       V
       = (V'Old
          with delta
            Top =>
              Natural'Min (V.Top'Old + By, Max_Top (Total, V.Height'Old)));

   procedure Scroll_Up (V : in out Viewport; By : Dimension)
   with
     Global => null,
     Post   =>
       V
       = (V'Old
          with delta Top => (if V.Top'Old > By then V.Top'Old - By else 1));

   procedure Page_Down (V : in out Viewport; Total : Line_Total)
   with
     Global => null,
     Post   =>
       V
       = (V'Old
          with delta
            Top =>
              Natural'Min
                (V.Top'Old + V.Height'Old, Max_Top (Total, V.Height'Old)));

   procedure Page_Up (V : in out Viewport)
   with
     Global => null,
     Post   =>
       V
       = (V'Old
          with delta
            Top =>
              (if V.Top'Old > V.Height'Old
               then V.Top'Old - V.Height'Old
               else 1));

   procedure Half_Page_Down (V : in out Viewport; Total : Line_Total)
   with
     Global => null,
     Post   =>
       V
       = (V'Old
          with delta
            Top =>
              Natural'Min
                (V.Top'Old
                 + (if V.Height'Old = 0
                    then 0
                    else Natural'Max (1, V.Height'Old / 2)),
                 Max_Top (Total, V.Height'Old)));

   procedure Half_Page_Up (V : in out Viewport)
   with
     Global => null,
     Post   =>
       V
       = (V'Old
          with delta
            Top =>
              Natural'Max
                (1,
                 Integer (V.Top'Old)
                 - (if V.Height'Old = 0
                    then 0
                    else Natural'Max (1, V.Height'Old / 2))));

   procedure Go_Top (V : in out Viewport)
   with Global => null, Post => V = (V'Old with delta Top => 1);

   procedure Go_Bottom (V : in out Viewport; Total : Line_Total)
   with
     Global => null,
     Post   => V = (V'Old with delta Top => Max_Top (Total, V.Height'Old));

   procedure Scroll_Right (V : in out Viewport; By : Dimension)
   with
     Global => null,
     Post   =>
       V = (V'Old with delta Left => Natural'Min (V.Left'Old + By, Max_Dim));

   procedure Scroll_Left (V : in out Viewport; By : Dimension)
   with
     Global => null,
     Post   =>
       V
       = (V'Old
          with delta Left => (if V.Left'Old > By then V.Left'Old - By else 0));

   --  The last content line currently visible (0 if the document is empty or
   --  the viewport has no height). Stated as a value, not just a range: what
   --  a list-shaped pane needs is the arithmetic itself, to decide whether a
   --  line it is about to select is on screen.
   function Last_Visible (V : Viewport; Total : Line_Total) return Line_Total
   with
     Global => null,
     Post   =>
       (if Total = 0 or else V.Height = 0
        then Last_Visible'Result = 0
        elsif V.Top + V.Height - 1 > Total
        then Last_Visible'Result = Total
        else Last_Visible'Result = V.Top + V.Height - 1);

end Tui.Pager.View;
