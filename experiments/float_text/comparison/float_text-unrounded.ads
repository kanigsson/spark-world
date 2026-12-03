--  Comparison-only Ada implementation of Russ Cox's unrounded scaling.

package Float_Text.Unrounded is
   function Format (P : Precision; Raw : Bits) return String
   with Pre => Is_Finite (P, Raw);
   function Parse (P : Precision; S : String) return Parse_Result;
end Float_Text.Unrounded;
