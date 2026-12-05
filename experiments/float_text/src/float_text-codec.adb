with Float_Text.Unrounded;

package body Float_Text.Codec
  with SPARK_Mode
is
   function Format (P : Precision; Raw : Bits) return String
   renames Unrounded.Format;

   function Parse (P : Precision; Text : String) return Parse_Result
   renames Unrounded.Parse;
end Float_Text.Codec;
