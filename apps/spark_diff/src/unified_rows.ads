with Unified_Syntax; use Unified_Syntax;
with Text_Lines;     use Text_Lines;

package Unified_Rows
  with SPARK_Mode, Pure, Always_Terminates
is
   --  A line adds one tag, so even LF-only files occupy at most twice their size.
   --  Each incomplete final line adds exactly one LF and one marker.
   Max_File : constant := (Max_Input - 256) / 4;
   function File_OK (Text : String) return Boolean
   is (Text'First = 1
       and then Text'Length <= Max_File
       and then (for all C of Text => C /= ASCII.NUL));
   function Indexed (Text : String; Ends : Boundaries) return Boolean
   is (Ends'First = 0
       and then Ends'Last in 0 .. Text'Length
       and then Ends (0) = 0
       and then Ends (Ends'Last) = Text'Length
       and then (for all I in 1 .. Ends'Last =>
                   I <= Ends (I)
                   and then Ends (I - 1) < Ends (I)
                   and then Ends (I) <= Text'Length
                   and then Ends (I) = Next_End (Text, Ends (I - 1))
                   and then (I = Ends'Last
                             or else Text (Ends (I)) = ASCII.LF)))
   with Pre => File_OK (Text);

   function Index (Text : String) return Boundaries
   with Pre => File_OK (Text), Post => Indexed (Text, Index'Result);

   subtype Tag is Character with Static_Predicate => Tag in ' ' | '+' | '-';
   function Incomplete (Text : String) return Boolean
   is (Text'Length > 0 and then Text (Text'Last) /= ASCII.LF);
   function Record_Image (Prefix : Tag; Line : String) return String
   is (if Incomplete (Line)
       then Prefix & Line & ASCII.LF & Marker
       else Prefix & Line)
   with
     Pre  => Line'Length <= Max_File,
     Post =>
       Record_Image'Result'First = 1
       and then Record_Image'Result (1) = Prefix
       and then Record_Image'Result'Length
                = 1
                  + Line'Length
                  + (if Incomplete (Line) then 1 + Marker'Length else 0);

   function Wire_End
     (Text : String; Ends : Boundaries; I : Natural) return Natural
   is (Ends (I)
       + I
       + (if I = Ends'Last and then Incomplete (Text)
          then 1 + Marker'Length
          else 0))
   with
     Pre  =>
       File_OK (Text) and then Indexed (Text, Ends) and then I in Ends'Range,
     Post => Wire_End'Result <= 2 * Text'Length + Marker'Length + 1;

   function Row (Text : String; Ends : Boundaries; I : Positive) return String
   is (Text (Ends (I - 1) + 1 .. Ends (I)))
   with
     Pre  =>
       File_OK (Text) and then Indexed (Text, Ends) and then I <= Ends'Last,
     Post =>
       Row'Result'Length > 0
       and then (for all J in Row'Result'First .. Row'Result'Last - 1 =>
                   Row'Result (J) /= ASCII.LF);

   function Has_Row
     (Output, Text : String; Ends : Boundaries; Prefix : Tag; I : Positive)
      return Boolean
   is (Output
         (Output'First
          + Wire_End (Text, Ends, I - 1)
          .. Output'First - 1 + Wire_End (Text, Ends, I))
       = Record_Image (Prefix, Row (Text, Ends, I)))
   with
     Pre =>
       File_OK (Text)
       and then Indexed (Text, Ends)
       and then I <= Ends'Last
       and then Output'First >= 1
       and then Output'Last <= Max_Input
       and then Wire_End (Text, Ends, I) <= Output'Length;

   function Encoded
     (Output, Text : String; Ends : Boundaries; Prefix : Tag) return Boolean
   is (Output'Length = Wire_End (Text, Ends, Ends'Last)
       and then (for all I in 1 .. Ends'Last =>
                   Wire_End (Text, Ends, I) <= Output'Length
                   and then Has_Row (Output, Text, Ends, Prefix, I)))
   with
     Pre =>
       File_OK (Text)
       and then Indexed (Text, Ends)
       and then Output'First >= 1
       and then Output'Last <= Max_Input;

   procedure Read_Row
     (Wire, Text : String;
      Ends       : Boundaries;
      Prefix     : Tag;
      Base, Tail : Natural;
      I          : Positive)
   with
     Ghost,
     Pre  =>
       File_OK (Text)
       and then Indexed (Text, Ends)
       and then I <= Ends'Last
       and then Wire'First = 1
       and then Wire'Length <= Max_Input
       and then Base <= Tail
       and then Tail <= Wire'Length
       and then Encoded (Wire (Base + 1 .. Tail), Text, Ends, Prefix),
     Post =>
       (declare
          First : constant Natural := Base + Wire_End (Text, Ends, I - 1) + 1;
          Last  : constant Natural := Base + Wire_End (Text, Ends, I);
        begin
          First in 1 .. Last
          and then Last <= Tail
          and then Wire (First) = Prefix
          and then Wire (First .. Last)
                   = Record_Image (Prefix, Row (Text, Ends, I)));
   procedure Write
     (Text : String; Ends : Boundaries; Prefix : Tag; Output : out String)
   with
     Pre  =>
       File_OK (Text)
       and then Indexed (Text, Ends)
       and then Output'First >= 1
       and then Output'Last <= Max_Input
       and then Output'Length = Wire_End (Text, Ends, Ends'Last),
     Post =>
       Encoded (Output, Text, Ends, Prefix)
       and then (for all C of Output => C /= ASCII.NUL);
end Unified_Rows;
