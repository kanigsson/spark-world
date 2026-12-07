with Tui.Text;
with Tui.Surface;
with Tui.UTF8;
with Tui.Width;

--  Byte decoding and an independent observation of one display column.

package Tui.Pager.Layout
  with SPARK_Mode, Always_Terminates
is
   use type Tui.Surface.Cell;
   Max_Column : constant := Max_Dim + Tui.Surface.Max_Extent + 256;
   type Unit is record
      Code    : Tui.Code_Point;
      Bytes   : Positive range 1 .. 4;
      Columns : Natural range 0 .. 256;
   end record;

   function Byte_At
     (Text : Tui.Text.Buffer; Pos, Offset : Natural) return Tui.Byte
   is (if Offset <= Text'Last - Pos then Text (Pos + Offset) else 0)
   with Pre => Pos in Text'Range and then Offset <= 3;

   function Value
     (B0, B1, B2, B3 : Tui.Byte; Avail : Positive) return Tui.Code_Point
   is (case Tui.UTF8.Sequence_Length (B0, B1, B2, B3, Avail) is
         when 0      => Tui.UTF8.Replacement,
         when 1      => Natural (B0),
         when 2      => Tui.UTF8.Scalar_2 (B0, B1),
         when 3      => Tui.UTF8.Scalar_3 (B0, B1, B2),
         when others => Tui.UTF8.Scalar_4 (B0, B1, B2, B3));

   function Decoded
     (Text : Tui.Text.Buffer; Pos, Col : Natural; Tab : Tab_Width; D : Unit)
      return Boolean
   is (D.Bytes
       = Natural'Max
           (1,
            Tui.UTF8.Sequence_Length
              (Text (Pos),
               Byte_At (Text, Pos, 1),
               Byte_At (Text, Pos, 2),
               Byte_At (Text, Pos, 3),
               Text'Last - Pos + 1))
       and then D.Code
                = Value
                    (Text (Pos),
                     Byte_At (Text, Pos, 1),
                     Byte_At (Text, Pos, 2),
                     Byte_At (Text, Pos, 3),
                     Text'Last - Pos + 1)
       and then D.Columns
                = (if D.Code = 9
                   then Tab - Col mod Tab
                   else Tui.Width.Char_Width (D.Code)))
   with
     Ghost,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body"),
     Pre      => Pos in Text'Range and then Col <= Max_Column;

   function Decode_At
     (Text : Tui.Text.Buffer; Pos, Col : Natural; Tab : Tab_Width) return Unit
   with
     Pre  => Pos in Text'Range and then Col <= Max_Column,
     Post =>
       Decode_At'Result.Bytes <= Text'Last - Pos + 1
       and then Decoded (Text, Pos, Col, Tab, Decode_At'Result);

   function Head (Code : Tui.Code_Point) return Tui.Surface.Cell
   is ((Glyph                   => Wide_Wide_Character'Val (Code),
        Foreground | Background => Tui.Surface.Default_Color,
        Attributes              => Tui.Surface.Plain));

   --  Observe one source display column without constructing a surface.
   --  Tabs and wide-character continuation cells are blank; controls and
   --  combining marks consume bytes without advancing the display column.
   function Pixel
     (Text : Tui.Text.Buffer; Pos, Col, Want : Natural; Tab : Tab_Width)
      return Tui.Surface.Cell
   is (if Pos > Text'Last or else Col > Want
       then Tui.Surface.Blank_Cell
       elsif Col = Want
         and then Decode_At (Text, Pos, Col, Tab).Columns > 0
         and then Decode_At (Text, Pos, Col, Tab).Code /= 9
       then Head (Decode_At (Text, Pos, Col, Tab).Code)
       elsif Want < Col + Decode_At (Text, Pos, Col, Tab).Columns
       then Tui.Surface.Blank_Cell
       else
         Pixel
           (Text,
            Pos + Decode_At (Text, Pos, Col, Tab).Bytes,
            Col + Decode_At (Text, Pos, Col, Tab).Columns,
            Want,
            Tab))
   with
     Ghost,
     Annotate           => (GNATprove, Hide_Info, "Expression_Function_Body"),
     Pre                =>
       Pos in Text'First .. Text'Last + 1
       and then Col <= Max_Column
       and then Want <= Max_Column - 256,
     Post               =>
       not Pixel'Result.Attributes.Inverse
       and then (if Pos > Text'Last or else Col > Want
                 then Pixel'Result = Tui.Surface.Blank_Cell),
     Subprogram_Variant => (Increases => Pos);
   function After_Step
     (Text           : Tui.Text.Buffer;
      Pos, Col, Want : Natural;
      Tab            : Tab_Width;
      D              : Unit) return Tui.Surface.Cell
   is (if Col > Want
       then Tui.Surface.Blank_Cell
       elsif Col = Want and then D.Columns > 0 and then D.Code /= 9
       then Head (D.Code)
       elsif Want < Col + D.Columns
       then Tui.Surface.Blank_Cell
       else Pixel (Text, Pos + D.Bytes, Col + D.Columns, Want, Tab))
   with
     Ghost,
     Pre =>
       Pos in Text'Range
       and then Col <= Max_Column
       and then Want <= Max_Column - 256
       and then D = Decode_At (Text, Pos, Col, Tab);

   procedure Advance_Columns
     (Text     : Tui.Text.Buffer;
      Pos, Col : Natural;
      Left     : Dimension;
      Width    : Tui.Surface.Col_Count;
      Tab      : Tab_Width;
      D        : Unit)
   with
     Ghost,
     Pre  =>
       Pos in Text'Range
       and then Col <= Max_Column
       and then D = Decode_At (Text, Pos, Col, Tab),
     Post =>
       (for all C in Tui.Surface.Col_Index range 1 .. Width =>
          Pixel (Text, Pos, Col, Left + Natural (C) - 1, Tab)
          = After_Step (Text, Pos, Col, Left + Natural (C) - 1, Tab, D))
       and then (for all C in Tui.Surface.Col_Index range 1 .. Width =>
                   (if Left + Natural (C) - 1 >= Col + D.Columns
                    then
                      Pixel (Text, Pos, Col, Left + Natural (C) - 1, Tab)
                      = Pixel
                          (Text,
                           Pos + D.Bytes,
                           Col + D.Columns,
                           Left + Natural (C) - 1,
                           Tab)));
end Tui.Pager.Layout;
