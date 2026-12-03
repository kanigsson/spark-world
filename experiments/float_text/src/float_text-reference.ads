package Float_Text.Reference
  with SPARK_Mode, Always_Terminates
is
   function Format (P : Precision; Raw : Bits) return String
   with Pre => Is_Finite (P, Raw);
   function Parse (P : Precision; Text : String) return Parse_Result
   with
     Post =>
       (if Parse'Result.Status = Ok then Is_Finite (P, Parse'Result.Raw));
end Float_Text.Reference;
