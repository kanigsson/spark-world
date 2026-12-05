with Float_Text.Unrounded;

--  The public codec uses the Cox parser and formatter at both precisions.
--  These renamings share the contracts for decimal syntax, signs and
--  bit-for-bit recovery of every finite encoding.

package Float_Text.Codec
  with SPARK_Mode, Always_Terminates
is
   function Numerical_Recovery (P : Precision; Raw : Bits) return Boolean
   renames Unrounded.Numerical_Recovery;

   function Format (P : Precision; Raw : Bits) return String
   renames Unrounded.Format;

   function Parse (P : Precision; Text : String) return Parse_Result
   renames Unrounded.Parse;
end Float_Text.Codec;
