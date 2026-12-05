with Float_Text.Syntax;
--  Conversion using the Cox unrounded-scaling algorithm.

package Float_Text.Unrounded
  with SPARK_Mode, Always_Terminates
is
   --  Optional sign, decimal digits with an optional point, optional signed
   --  e/E exponent. At least one mantissa digit is required. Nearest/even.
   --  Overflow includes the midpoint above the maximum finite value.
   function Parse (P : Precision; S : String) return Parse_Result
   with
     Post =>
       ((Parse'Result.Status /= Invalid) = Syntax.Valid (S))
       and then (if Syntax.Valid (S) and then Syntax.Zero_Mantissa (S)
                 then
                   Parse'Result
                   = (Ok, (if S (S'First) = '-' then Sign_Bit (P) else 0)))
       and then (if Parse'Result.Status = Ok
                 then
                   Is_Finite (P, Parse'Result.Raw)
                   and ((Parse'Result.Raw >= Sign_Bit (P))
                        = (S'Length > 0 and then S (S'First) = '-')));

   --  The selected decimal is in range and lies in the original magnitude's
   --  rounding cell on the parser grid. Both signed zeros satisfy this as well.
   function Numerical_Recovery (P : Precision; Raw : Bits) return Boolean
   with Ghost, Pre => Is_Finite (P, Raw);

   --  Shortest round-tripping coefficient, nearest, with even decimal ties.
   --  Scientific notation, with the exponent omitted when zero.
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
                   = (Raw >= Sign_Bit (P)))
       and then (if Numerical_Recovery (P, Raw)
                 then Parse (P, Format'Result) = (Ok, Raw));
end Float_Text.Unrounded;
