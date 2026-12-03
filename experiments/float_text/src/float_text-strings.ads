with Float_Text.Exact;

private package Float_Text.Strings
  with SPARK_Mode, Always_Terminates
is
   use Exact.Big;
   subtype Decimal_Order is Integer range -400 .. 400;
   type Numeral is record
      Valid, Negative : Boolean := False;
      First, Last     : Positive := 1;
      Order           : Decimal_Order := 0;
      --  Leading 18 significant digits and whether any omitted digit is nonzero.
      Lead            : Bits := 0;
      Count           : Natural range 0 .. 18 := 0;
      Tail            : Boolean := False;
   end record;
   function Scan (S : String) return Numeral
   with
     Post =>
       (if Scan'Result.Valid and Scan'Result.Count > 0
        then
          Scan'Result.First in S'Range
          and Scan'Result.Last in S'Range
          and Scan'Result.First <= Scan'Result.Last)
       and (if Scan'Result.Valid
            then
              Scan'Result.Negative = (S'Length > 0 and then S (S'First) = '-'))
       and Scan'Result.Lead < 10**18
       and (Scan'Result.Count = 0 or Scan'Result.Lead > 0);

   type Coordinate is record
      Floor  : Valid_Big_Integer;
      Sticky : Boolean;
   end record;
   function Coordinates
     (P : Precision; S : String; N : Numeral) return Coordinate
   with
     Pre  => N.First in S'Range and N.Last in S'Range,
     Post => Coordinates'Result.Floor >= 0;

   function Signed_Result
     (P : Precision; Negative : Boolean; Mag : Bits) return Parse_Result
   with
     Pre  => Mag <= Infinity (P),
     Post =>
       (if Signed_Result'Result.Status = Ok
        then
          Is_Finite (P, Signed_Result'Result.Raw)
          and (Signed_Result'Result.Raw >= Sign_Bit (P)) = Negative);
   function Decimal_Digits (Value : Bits) return String
   with
     Post =>
       Decimal_Digits'Result'Length in 1 .. 20
       and then Decimal_Digits'Result (Decimal_Digits'Result'First)
                in '0' .. '9';
   function Scientific
     (Negative : Boolean; Digits_Text : String; K : Integer) return String
   with
     Pre  =>
       Digits_Text'Length in 1 .. Exact.Capacity
       and then Digits_Text (Digits_Text'First) in '0' .. '9',
     Post =>
       Scientific'Result'Length > 0
       and then (Scientific'Result (Scientific'Result'First) = '-') = Negative;
end Float_Text.Strings;
