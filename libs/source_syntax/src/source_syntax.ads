--  Lightweight syntax policy for source files and lines inside a unified
--  diff. This is deliberately lexical and dependency-free: language
--  detection and token classification remain SPARK instead of moving app
--  state behind a parser FFI boundary.

with Tui.Text;
with Tui.Pager;

package Source_Syntax
  with SPARK_Mode => On
is

   type Language is
     (Plain,
      Ada_Lang,
      C_Family,
      Markdown,
      OCaml_Lang,
      Python_Like,
      Shell_Like,
      Config);

   function Path_Language (Path : String) return Language
   with Global => null;

   --  A --- a/path or +++ b/path header selects the language for following
   --  hunk lines. /dev/null does not erase the language learned from the
   --  other side of a deletion.
   procedure Header_Language
     (Line : Tui.Text.Buffer; Found : out Boolean; Lang : out Language)
   with Global => null;

   function Language_At
     (Content : Tui.Text.Buffer;
      Idx     : Tui.Text.Index;
      N       : Tui.Text.Line_Number) return Language
   with
     Global => null,
     Pre    =>
       N <= Tui.Text.Line_Count (Idx)
       and then Content'First = 1
       and then Content'Last >= Tui.Text.Scanned_Bytes (Idx);

   function Is_Identifier_Start (B : Tui.Text.Byte) return Boolean
   with Global => null;

   function Is_Identifier (B : Tui.Text.Byte) return Boolean
   with Global => null;

   function Is_Digit (B : Tui.Text.Byte) return Boolean
   is (B in Character'Pos ('0') .. Character'Pos ('9'));

   function Is_Keyword
     (Line : Tui.Text.Buffer;
      From : Tui.Text.Byte_Index;
      To   : Tui.Text.Byte_Index;
      Lang : Language) return Boolean
   with
     Global => null,
     Pre    => From in Line'Range and then To in From .. Line'Last;

   function Starts_Comment
     (Line : Tui.Text.Buffer; Pos : Tui.Text.Byte_Index; Lang : Language)
      return Boolean
   with
     Global => null,
     Pre    => Pos in Line'Range,
     Post   => (if Starts_Comment'Result then Natural (Line (Pos)) /= 10);

   --  Number of leading bytes occupied by the explorer's optional source
   --  gutter. A malformed gutter consumes the line rather than colouring its
   --  line number as source.
   function Content_Offset
     (Line : Tui.Text.Buffer; Has_Gutter : Boolean) return Tui.Text.Byte_Count
   with Global => null, Post => Content_Offset'Result <= Line'Length;

   --  Display column immediately before Offset bytes of Line, saturated at
   --  the pager's maximum horizontal coordinate.
   function Display_Column
     (Line : Tui.Text.Buffer; Offset : Tui.Text.Byte_Count)
      return Tui.Pager.Dimension
   with Global => null, Pre => Offset <= Line'Length;

end Source_Syntax;
