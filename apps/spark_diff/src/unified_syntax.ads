with Unified_Numbers;
--  All cursors count consumed bytes. A hunk range counts lines before
--  the first affected line, including for an insertion at offset zero.

package Unified_Syntax
  with SPARK_Mode, Pure, Always_Terminates
is
   Max_Input : constant := Unified_Numbers.Max_Input;
   subtype Offset is Unified_Numbers.Offset;
   type Span is record
      Before, Count : Offset;
   end record;
   type Header is record
      Valid              : Boolean;
      Old_File, New_File : Span;
   end record;
   Invalid   : constant Header := (False, (0, 0), (0, 0));

   function Hunk (Line : String) return Header
   with Pre => Line'First >= 1 and then Line'Last <= Max_Input;

   function Printable (R : Span) return Boolean
   is (R.Count = 0 or else R.Before < Max_Input);
   function Image (Old_File, New_File : Span) return String
   with
     Pre  =>
       Printable (Old_File)
       and then Printable (New_File)
       and then (Old_File.Count > 0 or New_File.Count > 0),
     Post =>
       Image'Result'First = 1
       and then Image'Result'Length in 1 .. 64
       and then Hunk (Image'Result) = (True, Old_File, New_File)
       and then (for all C of Image'Result => C not in ASCII.NUL | ASCII.LF);

   procedure Read_Header_Image (Line : String; A, B : Span)
   with
     Ghost,
     Pre  =>
       Line'First = 1
       and then Line'Last <= Max_Input
       and then Printable (A)
       and then Printable (B)
       and then (A.Count > 0 or B.Count > 0)
       and then Line = Image (A, B),
     Post => Hunk (Line) = (True, A, B);

   Marker : constant String := "\ No newline at end of file" & ASCII.LF;
   function Starts
     (Text : String; At_Byte : Natural; Prefix : String) return Boolean
   is (At_Byte <= Text'Length
       and then Prefix'Length <= Text'Length - At_Byte
       and then Text (At_Byte + 1 .. At_Byte + Prefix'Length) = Prefix)
   with Pre => Text'First = 1 and then Text'Length <= Max_Input;
end Unified_Syntax;
