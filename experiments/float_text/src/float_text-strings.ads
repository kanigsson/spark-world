with Float_Text.Syntax;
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
       (Scan'Result.Valid = Syntax.Valid (S))
       and (if Scan'Result.Valid
            then (Scan'Result.Count = 0) = Syntax.Zero_Mantissa (S))
       and (if Scan'Result.Valid and Scan'Result.Count > 0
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
       (Signed_Result'Result.Status
        = (if Mag = Infinity (P) then Overflow else Ok))
       and then (if Signed_Result'Result.Status = Ok
                 then
                   Is_Finite (P, Signed_Result'Result.Raw)
                   and Signed_Result'Result.Raw
                       = Mag + (if Negative then Sign_Bit (P) else 0)
                   and ((Signed_Result'Result.Raw >= Sign_Bit (P))
                        = Negative));
   --  Dropping decimal places by successive Euclidean division avoids an
   --  unrepresentable 10**20 when specifying the full 64-bit word range.
   function Drop_Digits (V : Bits; Places : Natural) return Bits
   is (if Places = 0 then V else Drop_Digits (V, Places - 1) / 10)
   with Ghost, Subprogram_Variant => (Decreases => Places);

   function Last_Digit (V : Bits) return Character
   is (Character'Val (Character'Pos ('0') + Natural (V mod 10)));

   function Spells (S : String; V : Bits) return Boolean
   is (S'Length in 1 .. 20
       and then (S'Length = 1 or else S (S'First) /= '0')
       and then Drop_Digits (V, S'Length) = 0
       and then (for all J in S'Range =>
                   S (J) = Last_Digit (Drop_Digits (V, S'Last - J))))
   with Ghost;

   function Zero_Image (Negative : Boolean) return String
   with
     Post =>
       Zero_Image'Result = (if Negative then "-0" else "0")
       and then Syntax.Valid (Zero_Image'Result);

   function Decimal_Digits (Value : Bits) return String
   with
     Post =>
       Spells (Decimal_Digits'Result, Value)
       and then Decimal_Digits'Result'Length in 1 .. 20
       and then (for all C of Decimal_Digits'Result => C in '0' .. '9');
   function Join_Fields
     (Negative : Boolean; D, Exp : String; Exp_Negative : Boolean)
      return String
   is ((if Negative then "-" else "")
       & D (D'First)
       & (if D'Length > 1 then "." & D (D'First + 1 .. D'Last) else "")
       & (if Exp'Length = 0 then "" elsif Exp_Negative then "e-" else "e")
       & Exp)
   with Pre => D'Length in 1 .. Exact.Capacity and Exp'Length <= 20, Inline;

   function Adjusted_Exponent
     (K : Integer; Length : Positive) return Long_Long_Integer
   is (Long_Long_Integer (K) + Long_Long_Integer (Length) - 1);

   function Scientific
     (Negative : Boolean; Digits_Text : String; K : Integer) return String
   with
     Pre  =>
       Digits_Text'Length in 1 .. Exact.Capacity
       and then (for all C of Digits_Text => C in '0' .. '9'),
     Post =>
       (declare
          E : constant Long_Long_Integer :=
            Adjusted_Exponent (K, Digits_Text'Length);
        begin
          Scientific'Result
          = Join_Fields
              (Negative,
               Digits_Text,
               (if E = 0 then "" else Decimal_Digits (Bits (abs E))),
               E < 0))
       and then Syntax.Valid (Scientific'Result)
       and then Scientific'Result'Length > 0
       and then (Scientific'Result (Scientific'Result'First) = '-') = Negative;
end Float_Text.Strings;
