with Float_Text.Syntax;

package Float_Text.Reference
  with SPARK_Mode, Always_Terminates
is
   function Format (P : Precision; Raw : Bits) return String
   with
     Pre  => Is_Finite (P, Raw),
     Post =>
       Syntax.Valid (Format'Result)
       and then Format'Result'Length > 0
       and then (if Raw = 0
                 then Format'Result = "0"
                 elsif Raw = Sign_Bit (P)
                 then Format'Result = "-0"
                 else
                   (Format'Result (Format'Result'First) = '-')
                   = (Raw >= Sign_Bit (P)));
   function Parse (P : Precision; Text : String) return Parse_Result
   with
     Post =>
       ((Parse'Result.Status /= Invalid) = Syntax.Valid (Text))
       and then (if Syntax.Valid (Text) and then Syntax.Zero_Mantissa (Text)
                 then
                   Parse'Result
                   = (Ok,
                      (if Text (Text'First) = '-' then Sign_Bit (P) else 0)))
       and then (if Parse'Result.Status = Ok
                 then
                   Is_Finite (P, Parse'Result.Raw)
                   and (Parse'Result.Raw >= Sign_Bit (P))
                       = (Text'Length > 0 and then Text (Text'First) = '-'));
end Float_Text.Reference;
