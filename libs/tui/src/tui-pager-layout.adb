package body Tui.Pager.Layout
  with SPARK_Mode
is
   function Decode_At
     (Text : Tui.Text.Buffer; Pos, Col : Natural; Tab : Tab_Width) return Unit
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Decoded);
      Code : Tui.Code_Point;
      Len  : Positive;
   begin
      Tui.UTF8.Decode
        (Text (Pos),
         Byte_At (Text, Pos, 1),
         Byte_At (Text, Pos, 2),
         Byte_At (Text, Pos, 3),
         Text'Last - Pos + 1,
         Code,
         Len);
      return
        (Code,
         Len,
         (if Code = 9
          then Tab - Col mod Tab
          else Tui.Width.Char_Width (Code)));
   end Decode_At;
   procedure Advance_Columns
     (Text     : Tui.Text.Buffer;
      Pos, Col : Natural;
      Left     : Dimension;
      Width    : Tui.Surface.Col_Count;
      Tab      : Tab_Width;
      D        : Unit)
   is
      pragma
        Annotate (GNATprove, Unhide_Info, "Expression_Function_Body", Pixel);
   begin
      for C in Tui.Surface.Col_Index range 1 .. Width loop
         pragma
           Assert
             (Pixel (Text, Pos, Col, Left + Natural (C) - 1, Tab)
                = After_Step (Text, Pos, Col, Left + Natural (C) - 1, Tab, D));
         pragma
           Loop_Invariant
             (for all K in Tui.Surface.Col_Index range 1 .. C =>
                Pixel (Text, Pos, Col, Left + Natural (K) - 1, Tab)
                = After_Step (Text, Pos, Col, Left + Natural (K) - 1, Tab, D));
      end loop;
   end Advance_Columns;
end Tui.Pager.Layout;
