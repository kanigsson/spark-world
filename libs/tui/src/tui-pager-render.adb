with Tui.Pager.Layout;

package body Tui.Pager.Render
  with SPARK_Mode => On
is

   use Tui.Surface;
   use type Layout.Unit;

   --  UTF-8 decoding lives in the shared Tui.UTF8 codec; this crate only pulls
   --  each line's bytes out of the buffer and hands them over. Ill-formed input
   --  comes back as U+FFFD, which Char_Width treats like any other glyph.

   ---------------------------------------------------------------------------
   --  Draw one content line into row R, honouring scroll/tab/width.
   ---------------------------------------------------------------------------

   function Column_State
     (Bytes          : Tui.Text.Buffer;
      Pos, Col, Want : Natural;
      Tab            : Tab_Width;
      Value          : Cell) return Boolean
   is (if Want < Col
       then Value = Layout.Pixel (Bytes, Bytes'First, 0, Want, Tab)
       else
         Value = Blank_Cell
         and then Layout.Pixel (Bytes, Bytes'First, 0, Want, Tab)
                  = Layout.Pixel (Bytes, Pos, Col, Want, Tab))
   with
     Ghost,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body"),
     Pre      =>
       Bytes'First >= 1
       and then Pos in Bytes'First .. Bytes'Last + 1
       and then Col <= Layout.Max_Column
       and then Want <= Layout.Max_Column - 256;

   function Progress
     (Target   : Tui.Surface.Surface;
      Bytes    : Tui.Text.Buffer;
      Left     : Dimension;
      Tab      : Tab_Width;
      R        : Row_Index;
      Pos, Col : Natural) return Boolean
   is (for all C in Col_Index range 1 .. Target.Cols =>
         Column_State
           (Bytes, Pos, Col, Left + Natural (C) - 1, Tab, Get (Target, R, C)))
   with
     Ghost,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body"),
     Pre      =>
       R <= Target.Rows
       and then Bytes'First >= 1
       and then Pos in Bytes'First .. Bytes'Last + 1
       and then Col <= Layout.Max_Column;

   procedure Advance_Cell
     (Bytes          : Tui.Text.Buffer;
      Pos, Col, Want : Natural;
      Tab            : Tab_Width;
      D              : Layout.Unit;
      Before, After  : Cell)
   with
     Ghost,
     Pre  =>
       Bytes'First >= 1
       and then Pos in Bytes'Range
       and then Col <= Layout.Max_Column
       and then Want <= Layout.Max_Column - 256
       and then Col + D.Columns <= Layout.Max_Column
       and then D = Layout.Decode_At (Bytes, Pos, Col, Tab)
       and then Column_State (Bytes, Pos, Col, Want, Tab, Before)
       and then Layout.Pixel (Bytes, Pos, Col, Want, Tab)
                = Layout.After_Step (Bytes, Pos, Col, Want, Tab, D)
       and then After
                = (if Want = Col and then D.Code /= 9 and then D.Columns > 0
                   then Layout.Head (D.Code)
                   else Before),
     Post =>
       Column_State (Bytes, Pos + D.Bytes, Col + D.Columns, Want, Tab, After)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Column_State);
   begin
      null;
   end Advance_Cell;

   procedure Start_Row
     (Target : Tui.Surface.Surface;
      Bytes  : Tui.Text.Buffer;
      Left   : Dimension;
      Tab    : Tab_Width;
      R      : Row_Index)
   with
     Ghost,
     Pre  =>
       R <= Target.Rows
       and then Bytes'First >= 1
       and then Bytes'Last = Bytes'First + Bytes'Length - 1
       and then (for all C in Col_Index range 1 .. Target.Cols =>
                   Get (Target, R, C) = Blank_Cell),
     Post => Progress (Target, Bytes, Left, Tab, R, Bytes'First, 0)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Progress);
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Column_State);
   begin
      null;
   end Start_Row;

   procedure Paint_Next
     (Target   : in out Tui.Surface.Surface;
      Bytes    : Tui.Text.Buffer;
      Left     : Dimension;
      Tab      : Tab_Width;
      R        : Row_Index;
      Pos, Col : in out Natural)
   with
     Pre  =>
       R <= Target.Rows
       and then Bytes'First >= 1
       and then Pos in Bytes'Range
       and then Col < Left + Natural (Target.Cols)
       and then Progress (Target, Bytes, Left, Tab, R, Pos, Col),
     Post =>
       Pos > Pos'Old
       and then Pos <= Bytes'Last + 1
       and then Col in Col'Old .. Left + Natural (Target.Cols) + 255
       and then Progress (Target, Bytes, Left, Tab, R, Pos, Col)
       and then (for all RR in Row_Index range 1 .. Target.Rows =>
                   (for all C in Col_Index range 1 .. Target.Cols =>
                      (if RR /= R
                       then Get (Target, RR, C) = Get (Target'Old, RR, C))))
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Progress);
      Before_Pos : constant Natural := Pos
      with Ghost;
      Before_Col : constant Natural := Col
      with Ghost;
      Saved      : constant Tui.Surface.Surface := Target
      with Ghost;
      D          : constant Layout.Unit :=
        Layout.Decode_At (Bytes, Pos, Col, Tab);
   begin
      Layout.Advance_Columns (Bytes, Pos, Col, Left, Target.Cols, Tab, D);
      if D.Code /= 9 and then D.Columns > 0 and then Col >= Left then
         Set (Target, R, Col_Index (Col - Left + 1), Layout.Head (D.Code));
      end if;
      Col := Col + D.Columns;
      Pos := Pos + D.Bytes;
      for C in Col_Index range 1 .. Target.Cols loop
         Advance_Cell
           (Bytes,
            Before_Pos,
            Before_Col,
            Left + Natural (C) - 1,
            Tab,
            D,
            Get (Saved, R, C),
            Get (Target, R, C));
         pragma
           Loop_Invariant
             (for all K in Col_Index range 1 .. C =>
                Column_State
                  (Bytes,
                   Pos,
                   Col,
                   Left + Natural (K) - 1,
                   Tab,
                   Get (Target, R, K)));
      end loop;
   end Paint_Next;

   procedure Finish_Row
     (Target   : Tui.Surface.Surface;
      Bytes    : Tui.Text.Buffer;
      Left     : Dimension;
      Tab      : Tab_Width;
      R        : Row_Index;
      Pos, Col : Natural)
   with
     Ghost,
     Pre  =>
       R <= Target.Rows
       and then Bytes'First >= 1
       and then Pos in Bytes'First .. Bytes'Last + 1
       and then Col <= Layout.Max_Column
       and then (Pos > Bytes'Last or else Col >= Left + Natural (Target.Cols))
       and then Progress (Target, Bytes, Left, Tab, R, Pos, Col),
     Post =>
       (for all C in Col_Index range 1 .. Target.Cols =>
          Get (Target, R, C)
          = Layout.Pixel (Bytes, Bytes'First, 0, Left + Natural (C) - 1, Tab))
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Progress);
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Column_State);
   begin
      for C in Col_Index range 1 .. Target.Cols loop
         if Left + Natural (C) - 1 >= Col then
            pragma Assert (Pos > Bytes'Last);
            pragma
              Assert
                (Layout.Pixel (Bytes, Pos, Col, Left + Natural (C) - 1, Tab)
                   = Blank_Cell);
         end if;
         pragma
           Assert
             (Get (Target, R, C)
                = Layout.Pixel
                    (Bytes, Bytes'First, 0, Left + Natural (C) - 1, Tab));
         pragma
           Loop_Invariant
             (for all K in Col_Index range 1 .. C =>
                Get (Target, R, K)
                = Layout.Pixel
                    (Bytes, Bytes'First, 0, Left + Natural (K) - 1, Tab));
      end loop;
   end Finish_Row;

   procedure Draw_Line
     (Target  : in out Tui.Surface.Surface;
      Content : Tui.Text.Buffer;
      Index   : Tui.Text.Index;
      Left    : Dimension;
      Tab     : Tab_Width;
      R       : Row_Index;
      N       : Line_Number)
   with
     Global => null,
     Pre    =>
       R <= Target.Rows
       and then Content'First = 1
       and then Content'Last >= Tui.Text.Scanned_Bytes (Index)
       and then N <= Tui.Text.Line_Count (Index)
       and then (for all C in Col_Index range 1 .. Target.Cols =>
                   Get (Target, R, C) = Blank_Cell),
     Post   =>
       (for all C in Col_Index range 1 .. Target.Cols =>
          Get (Target, R, C)
          = Layout.Pixel
              (Content
                 (Tui.Text.Line_Span (Index, N).Start
                  .. Tui.Text.Line_Span (Index, N).Start
                     + Tui.Text.Line_Span (Index, N).Length
                     - 1),
               Tui.Text.Line_Span (Index, N).Start,
               0,
               Left + Natural (C) - 1,
               Tab))
       and then (for all RR in Row_Index range 1 .. Target.Rows =>
                   (for all C in Col_Index range 1 .. Target.Cols =>
                      (if RR /= R
                       then Get (Target, RR, C) = Get (Target'Old, RR, C))))
   is
      S     : constant Tui.Text.Span := Tui.Text.Line_Span (Index, N);
      Bytes : Tui.Text.Buffer renames
        Content (S.Start .. S.Start + S.Length - 1);
      Pos   : Natural := S.Start;
      Col   : Natural := 0;
      Width : constant Natural := Natural (Target.Cols);
   begin
      Start_Row (Target, Bytes, Left, Tab, R);
      while Pos <= Bytes'Last and then Col < Left + Width loop
         pragma Loop_Invariant (Pos in Bytes'First .. Bytes'Last + 1);
         pragma Loop_Invariant (Col <= Left + Width + 255);
         pragma
           Loop_Invariant (Progress (Target, Bytes, Left, Tab, R, Pos, Col));
         pragma
           Loop_Invariant
             (for all RR in Row_Index range 1 .. Target.Rows =>
                (for all C in Col_Index range 1 .. Target.Cols =>
                   (if RR /= R
                    then
                      Get (Target, RR, C) = Get (Target'Loop_Entry, RR, C))));
         pragma Loop_Variant (Increases => Pos);
         Paint_Next (Target, Bytes, Left, Tab, R, Pos, Col);
      end loop;
      Finish_Row (Target, Bytes, Left, Tab, R, Pos, Col);
   end Draw_Line;

   ---------------------------------------------------------------------------
   --  Blank row R, then draw its content line (if any).
   ---------------------------------------------------------------------------

   procedure Draw_Row
     (Target  : in out Tui.Surface.Surface;
      Content : Tui.Text.Buffer;
      Index   : Tui.Text.Index;
      V       : Tui.Pager.View.Viewport;
      Tab     : Tui.Pager.Tab_Width;
      R       : Row_Index)
   with
     Global => null,
     Pre    =>
       R <= Target.Rows
       and then Content'First = 1
       and then Content'Last >= Tui.Text.Scanned_Bytes (Index),
     --  The row is blanked before it is drawn, so whatever it carried --
     --  a selection the host had put there -- is gone, and no other row
     --  is touched.
     Post   =>
       (for all C in Col_Index range 1 .. Target.Cols =>
          Get (Target, R, C) = Expected (Content, Index, V, R, C, Tab))
       and then (for all CC in Col_Index range 1 .. Target.Cols =>
                   not Get (Target, R, CC).Attributes.Inverse)
       and then (for all RR in Row_Index range 1 .. Target.Rows =>
                   (for all CC in Col_Index range 1 .. Target.Cols =>
                      (if RR /= R
                       then Get (Target, RR, CC) = Get (Target'Old, RR, CC))))
   is
      Total : constant Line_Total := Tui.Text.Line_Count (Index);
      N     : constant Natural := V.Top + (Natural (R) - 1);
   begin
      for C in 1 .. Target.Cols loop
         Set (Target, R, C, Blank_Cell);
         pragma
           Loop_Invariant
             (for all CC in Col_Index range 1 .. C =>
                Get (Target, R, CC) = Blank_Cell);
         pragma
           Loop_Invariant
             (for all RR in Row_Index range 1 .. Target.Rows =>
                (for all CC in Col_Index range 1 .. Target.Cols =>
                   (if RR /= R
                    then
                      Get (Target, RR, CC)
                      = Get (Target'Loop_Entry, RR, CC))));
      end loop;
      if N <= Total then
         Draw_Line (Target, Content, Index, V.Left, Tab, R, N);
      end if;
   end Draw_Row;

   ----------
   -- Draw --
   ----------

   procedure Draw
     (Target  : in out Tui.Surface.Surface;
      Content : Tui.Text.Buffer;
      Index   : Tui.Text.Index;
      V       : Tui.Pager.View.Viewport;
      Tab     : Tui.Pager.Tab_Width := Tui.Pager.Default_Tab_Width) is
   begin
      for R in 1 .. Target.Rows loop
         Draw_Row (Target, Content, Index, V, Tab, R);
         pragma
           Loop_Invariant
             (for all RR in Row_Index range 1 .. R =>
                (for all C in Col_Index range 1 .. Target.Cols =>
                   Get (Target, RR, C)
                   = Expected (Content, Index, V, RR, C, Tab)));
         pragma
           Loop_Invariant
             (for all RR in Row_Index range 1 .. R =>
                (for all CC in Col_Index range 1 .. Target.Cols =>
                   not Get (Target, RR, CC).Attributes.Inverse));
      end loop;
   end Draw;

end Tui.Pager.Render;
