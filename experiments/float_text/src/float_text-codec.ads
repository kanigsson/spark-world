package Float_Text.Codec
  with SPARK_Mode, Always_Terminates
is
   --  Shortest round-tripping coefficient, nearest, with even decimal ties.
   --  Scientific notation, with the exponent omitted when zero.
   function Format (P : Precision; Raw : Bits) return String
   with Pre => Is_Finite (P, Raw);

   --  Optional sign, decimal digits with an optional point, optional signed
   --  e/E exponent. At least one mantissa digit is required. Nearest/even.
   --  Overflow includes the midpoint above the maximum finite value.
   function Parse (P : Precision; Text : String) return Parse_Result
   with
     Post =>
       (if Parse'Result.Status = Ok then Is_Finite (P, Parse'Result.Raw));
end Float_Text.Codec;
