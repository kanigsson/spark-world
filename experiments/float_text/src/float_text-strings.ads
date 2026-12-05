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
   --  Evaluate a digit run left to right. Only short runs are used as
   --  numerical witnesses, so their values fit in one word.
   function Digit_Value (C : Character) return Bits
   is (if C in '0' .. '9'
       then Bits (Character'Pos (C) - Character'Pos ('0'))
       else 0)
   with Ghost;

   function Run_Value
     (S : String; First, Stop : Natural; Initial : Bits := 0) return Bits
   is (if Stop = First
       then Initial
       else
         Run_Value (S, First, Stop - 1, Initial)
         * 10
         + Digit_Value (S (S'First + (Stop - 1))))
   with
     Ghost,
     Pre                => First <= Stop and then Stop <= S'Length,
     Subprogram_Variant => (Decreases => Stop);

   function Exponent_Start (S : String; Last : Natural) return Natural
   is (if Last = S'Length then Last else Syntax.After_Sign (S, Last + 1))
   with Ghost, Pre => Last <= S'Length;

   function Short_Image (S : String) return Boolean
   is (declare
         M : constant Syntax.Mantissa_Span := Syntax.Mantissa (S);
       begin
         Syntax.Valid (S)
         and then M.Whole - M.Start = 1
         and then S (S'First + M.Start) /= '0'
         and then M.Last - M.Frac <= 17
         and then S'Length - Exponent_Start (S, M.Last) <= 3)
   with Ghost;

   function Signed_Order (Negative : Boolean; V : Bits) return Decimal_Order
   is (if V > 400
       then (if Negative then -400 else 400)
       elsif Negative
       then -Integer (V)
       else Integer (V))
   with Ghost;

   function Negative_Exponent (S : String; Last : Natural) return Boolean
   is (S'Length - Last >= 2 and then S (S'First + (Last + 1)) = '-')
   with Ghost, Pre => Last <= S'Length;

   function Read_Order (S : String; Last : Natural) return Decimal_Order
   is (Signed_Order
         (Negative_Exponent (S, Last),
          Run_Value (S, Exponent_Start (S, Last), S'Length)))
   with Ghost, Pre => Last <= S'Length;

   function Read_Short (S : String; N : Numeral) return Boolean
   is (declare
         M : constant Syntax.Mantissa_Span := Syntax.Mantissa (S);
       begin
         N.Valid
         and then not N.Tail
         and then N.Count = 1 + (M.Last - M.Frac)
         and then N.Lead
                  = Run_Value
                      (S, M.Frac, M.Last, Run_Value (S, M.Start, M.Whole))
         and then N.Order = Read_Order (S, M.Last))
   with Ghost, Pre => Short_Image (S);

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
       and (if Scan'Result.Valid and then Short_Image (S)
            then Read_Short (S, Scan'Result))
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

   --  Number of decimal places, capped at Limit. Twenty covers every word.
   function Word_Length (V : Bits; Limit : Positive := 20) return Positive
   is (if V < 10 or else Limit = 1
       then 1
       else 1 + Word_Length (V / 10, Limit - 1))
   with
     Ghost,
     Subprogram_Variant => (Decreases => Limit),
     Post               => Word_Length'Result <= Limit;

   function Decimal_Digits (Value : Bits) return String
   with
     Post =>
       Spells (Decimal_Digits'Result, Value)
       and then Decimal_Digits'Result'Length = Word_Length (Value)
       and then Decimal_Digits'Result'Length in 1 .. 20
       and then (if Value < 10**18 then Decimal_Digits'Result'Length <= 18)
       and then (if Value < 1_000 then Decimal_Digits'Result'Length <= 3)
       and then (if Value > 0
                 then
                   Decimal_Digits'Result (Decimal_Digits'Result'First) /= '0')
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

   function Has_Fields
     (S : String; Negative : Boolean; D, Exp : String; Exp_Negative : Boolean)
      return Boolean
   is (declare
         Sign  : constant Natural := Boolean'Pos (Negative);
         Frac  : constant Natural := Sign + 1 + Boolean'Pos (D'Length > 1);
         Last  : constant Natural := Frac + (D'Length - 1);
         Start : constant Natural :=
           Last
           + Boolean'Pos (Exp'Length > 0)
           + Boolean'Pos (Exp'Length > 0 and Exp_Negative);
       begin
         S'First = 1
         and then S'Length = Start + Exp'Length
         and then (S (1) = '-') = Negative
         and then Syntax.Mantissa (S).Start = Sign
         and then Syntax.Mantissa (S).Whole = Sign + 1
         and then Syntax.Mantissa (S).Frac = Frac
         and then Syntax.Mantissa (S).Last = Last
         and then Exponent_Start (S, Last) = Start
         and then S (Sign + 1) = D (D'First)
         and then (for all J in 1 .. D'Length - 1 =>
                     S (Frac + J) = D (D'First + J))
         and then (for all J in 0 .. Exp'Length - 1 =>
                     S (Start + 1 + J) = Exp (Exp'First + J))
         and then (if Exp'Length > 0 then (S (Last + 2) = '-') = Exp_Negative))
   with Ghost, Pre => D'Length in 1 .. Exact.Capacity and Exp'Length <= 20;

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
               E < 0)
          and then Has_Fields
                     (Scientific'Result,
                      Negative,
                      Digits_Text,
                      (if E = 0 then "" else Decimal_Digits (Bits (abs E))),
                      E < 0))
       and then Syntax.Valid (Scientific'Result)
       and then Scientific'Result'Length > 0
       and then (Scientific'Result (Scientific'Result'First) = '-') = Negative;
   function Word_Fields
     (S : String; Negative : Boolean; C : Bits; K : Integer) return Boolean
   is (declare
         D : constant String := Decimal_Digits (C);
         E : constant Long_Long_Integer := Adjusted_Exponent (K, D'Length);
       begin
         Syntax.Valid (S)
         and then Has_Fields
                    (S,
                     Negative,
                     D,
                     (if E = 0 then "" else Decimal_Digits (Bits (abs E))),
                     E < 0))
   with Ghost;

   --  Inverse of the actual renderer and scanner on short scientific images.
   procedure Recover_Image
     (Negative : Boolean; C : Bits; K : Integer; S : String)
   with
     Ghost,
     Pre  =>
       C in 1 .. 10**18 - 1
       and then K in -341 .. 310
       and then Word_Fields (S, Negative, C, K),
     Post =>
       (declare
          N : constant Numeral := Scan (S);
        begin
          N.Valid
          and then N.Negative = Negative
          and then N.Lead = C
          and then not N.Tail
          and then N.Count = Decimal_Digits (C)'Length
          and then N.Order = K + (N.Count - 1));
end Float_Text.Strings;
