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

   function Decimal_Digits (Value : Bits) return String
   with
     Post =>
       Spells (Decimal_Digits'Result, Value)
       and then Decimal_Digits'Result'Length in 1 .. 20
       and then (for all C of Decimal_Digits'Result => C in '0' .. '9');
   --  Meaning of the rendered fields, including the exponent adjustment for
   --  placing the point immediately after the first coefficient digit.
   function Scientific_Image
     (Text : String; Negative : Boolean; Digits_Text : String; K : Integer)
      return Boolean
   is (declare
         Head      : constant Positive := 1 + Boolean'Pos (Negative);
         Last      : constant Positive :=
           Head
           + Digits_Text'Length
           - 1
           + Boolean'Pos (Digits_Text'Length > 1);
         E         : constant Long_Long_Integer :=
           Long_Long_Integer (K) + Long_Long_Integer (Digits_Text'Length) - 1;
         Exp_Start : constant Positive := Last + 2 + Boolean'Pos (E < 0);
       begin
         Text'First = 1
         and then Last <= Text'Last
         and then (not Negative or else Text (1) = '-')
         and then Text (Head) = Digits_Text (Digits_Text'First)
         and then (Digits_Text'Length = 1
                   or else (Text (Head + 1) = '.'
                            and then Text (Head + 2 .. Last)
                                     = Digits_Text
                                         (Digits_Text'First
                                          + 1
                                          .. Digits_Text'Last)))
         and then (if E = 0
                   then Text'Last = Last
                   else
                     Exp_Start <= Text'Last
                     and then Text (Last + 1) = 'e'
                     and then (E > 0 or else Text (Last + 2) = '-')
                     and then Spells
                                (Text (Exp_Start .. Text'Last), Bits (abs E))))
   with Ghost, Pre => Digits_Text'Length in 1 .. Exact.Capacity;

   function Scientific
     (Negative : Boolean; Digits_Text : String; K : Integer) return String
   with
     Pre  =>
       Digits_Text'Length in 1 .. Exact.Capacity
       and then (for all C of Digits_Text => C in '0' .. '9'),
     Post =>
       Scientific_Image (Scientific'Result, Negative, Digits_Text, K)
       and then Syntax.Valid (Scientific'Result)
       and then Scientific'Result'Length > 0
       and then (Scientific'Result (Scientific'Result'First) = '-') = Negative;
end Float_Text.Strings;
