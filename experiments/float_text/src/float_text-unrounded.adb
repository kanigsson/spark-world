--  Adapted from Zig PR 37793 (MIT, see comparison/LICENSE-Zig).
with Float_Text.Exact;
with Float_Text.Cache_Math;
with Float_Text.Format_Proof;
with Float_Text.Scale_Proof;
with Float_Text.Exponents; use Float_Text.Exponents;
with Float_Text.Powers;
with Float_Text.Grids;
with Float_Text.Scaling;
with Float_Text.Strings;

package body Float_Text.Unrounded
  with SPARK_Mode
is
   use Interfaces;
   use Scaling;

   function Leading_Zeros (X : Bits) return Shift_Count
   with
     Pre  => X > 0,
     Post =>
       Shift_Left (X, Leading_Zeros'Result) >= 2**63
       and then Shift_Right
                  (Shift_Left (X, Leading_Zeros'Result), Leading_Zeros'Result)
                = X
       and then (if X < 2**53 then Leading_Zeros'Result >= 11)
       and then (if X <= 10**18 then Leading_Zeros'Result >= 4)
   is
      V : Bits := X;
      Z : Shift_Count := 0;
   begin
      if V < 2**32 then
         V := Shift_Left (V, 32);
         Z := Z + 32;
      end if;
      if V < 2**48 then
         V := Shift_Left (V, 16);
         Z := Z + 16;
      end if;
      if V < 2**56 then
         V := Shift_Left (V, 8);
         Z := Z + 8;
      end if;
      if V < 2**60 then
         V := Shift_Left (V, 4);
         Z := Z + 4;
      end if;
      if V < 2**62 then
         V := Shift_Left (V, 2);
         Z := Z + 2;
      end if;
      if V < 2**63 then
         V := Shift_Left (V, 1);
         Z := Z + 1;
      end if;
      pragma Assert (V = Shift_Left (X, Z));
      return Z;
   end Leading_Zeros;

   --  The half-ulp adds a bit below the lowest retained significand bit.
   --  Isolate the no-carry argument from the formatter's decimal arithmetic.
   procedure Upper_Endpoint (X : Bits; Z : Shift_Count)
   with
     Ghost,
     Pre  => Z > 0,
     Post =>
       Shift_Left (X, Z) < Shift_Left (X, Z) + Shift_Left (Bits'(1), Z - 1)
   is
      M    : constant Bits := Shift_Left (X, Z);
      S    : constant Shift_Count := Z - 1;
      Even : constant Bits := Shift_Left (X, 1);
      Half : constant Bits := Shift_Left (Bits'(1), S);
   begin
      --  Relate the machine shift counts before combining the two shifts.
      pragma Assert (Bits (Z) = Bits (S) + 1);
      pragma Assert (M = Shift_Left (Even, S));
      pragma Assert ((Even and 1) = 0);
      pragma
        Assert
          ((Shift_Left (Even, S) and Shift_Left (Bits'(1), S))
             = Shift_Left (Even and 1, S));
      pragma Assert (Half /= 0 and then (M and Half) = 0);
      pragma Assert (M + Half = (M or Half));
   end Upper_Endpoint;

   --  Two low bits distinguish exact, below-half, tie and above-half.
   function Nearest (U : Bits) return Bits
   is (Shift_Right (U + 1 + (Shift_Right (U, 2) and 1), 2))
   with
     Pre  => U <= Bits'Last - 2,
     Post =>
       Nearest'Result in U / 4 .. U / 4 + 1
       and then (case U mod 4 is
                   when 0 | 1  => Nearest'Result = U / 4,
                   when 2      => Nearest'Result mod 2 = 0,
                   when others => Nearest'Result = U / 4 + 1);

   --  Project the encoded endpoint onto the decimal integer grid,
   --  excluding an exact tie when the source significand is odd.
   function Lower (U : Bits; Odd : Bits) return Bits
   is ((U + 3 + Odd) / 4)
   with
     Pre  => U <= Bits'Last - 4 and Odd <= 1,
     Post => Lower'Result = U / 4 + Boolean'Pos (U mod 4 /= 0 or Odd = 1);

   function Upper (U : Bits; Odd : Bits) return Bits
   is (if U < Odd then 0 else (U - Odd) / 4)
   with
     Pre  => Odd <= 1,
     Post =>
       Upper'Result = U / 4 - Boolean'Pos (Odd = 1 and U >= 4 and U mod 4 = 0);

   function Window_Of (Lo, Hi, Center : Bits) return Grids.Window
   is ((Lo, Hi, Center / 2, Center mod 2 = 0));

   procedure Singleton (W : Grids.Window; D : Grids.Choice)
   with
     Ghost,
     Pre  =>
       (declare
          Final : constant Grids.Window := Grids.At_Level (W, D.Removed);
        begin
          D.Coefficient in 1 .. 10**18
          and then D.Coefficient mod 10 /= 0
          and then Final.Low = D.Coefficient
          and then Final.High = D.Coefficient),
     Post => Grids.Is_Choice (W, D)
   is
   begin
      null;
   end Singleton;

   function Choose
     (Lo, Hi, M : Bits; C : Power; S : Shift_Count) return Grids.Choice
   with
     Pre  => Lo in 1 .. Hi and Hi <= 10**18 and M mod 512 = 0 and S >= 5,
     Post =>
       Grids.Is_Choice
         (Window_Of (Lo, Hi, Full_Scale (M, C, S)), Choose'Result)
   is
      Tens : constant Bits := Hi / 10;
      W    : constant Grids.Window := Window_Of (Lo, Hi, Full_Scale (M, C, S))
      with Ghost;
   begin
      --  A unique candidate with a nonzero last digit is already on the
      --  coarsest grid. Its selection needs no center multiplication.
      if Lo = Hi and then Lo mod 10 /= 0 then
         Singleton (W, (Lo, 0));
         return (Lo, 0);
      elsif Tens mod 10 /= 0
        and then Tens = Lo / 10 + Boolean'Pos (Lo mod 10 /= 0)
      then
         Singleton (W, (Tens, 1));
         return (Tens, 1);
      end if;
      return
        Grids.Select_Coefficient (Window_Of (Lo, Hi, Scale_Aligned (M, C, S)));
   end Choose;

   function Past_Midpoint (U, Unit, Index : Bits) return Boolean
   is (U / Unit > Index
       or else (U / Unit = Index
                and then (U mod Unit > Unit / 2
                          or else (U mod Unit = Unit / 2
                                   and Index mod 2 = 1))))
   with Ghost, Pre => Unit in 4 | 8;

   --  In quarter-ulp units consecutive code points are four apart below
   --  the next binade and eight apart above it. Compare without forming
   --  the coordinate of a distant raw encoding (it could exceed 64 bits).
   function Past_Boundary
     (P : Precision; F : Field_Index; U, Raw : Bits) return Boolean
   is (declare
         H     : constant Bits := Exact.Hidden (P);
         Base  : constant Bits := Bits (F - 1) * H;
         Pivot : constant Bits := Base + 2 * H;
       begin
         (if Raw < Base
          then True
          elsif Raw < Pivot
          then Past_Midpoint (U, 4, Raw - Base)
          elsif U < 8 * H
          then False
          else Past_Midpoint (U - 8 * H, 8, Raw - Pivot)))
   with Ghost;

   function In_Cell
     (P : Precision; F : Field_Index; U, Raw : Bits) return Boolean
   is (Raw <= Infinity (P)
       and then (Raw = 0 or else Past_Boundary (P, F, U, Raw - 1))
       and then (Raw = Infinity (P) or else not Past_Boundary (P, F, U, Raw)))
   with Ghost;

   function Round_On_Grid (U : Bits; Coarse : Boolean) return Bits
   is (Nearest (if Coarse then Shift_Right (U, 1) or (U and 1) else U))
   with
     Pre  => U <= Bits'Last - 2,
     Post =>
       (declare
          Unit : constant Bits := (if Coarse then 8 else 4);
          M    : constant Bits := Round_On_Grid'Result;
        begin
          M in U / Unit .. U / Unit + 1
          and then not Past_Midpoint (U, Unit, M)
          and then (M = 0 or else Past_Midpoint (U, Unit, M - 1))),
     Inline;

   function Encode (P : Precision; F : Field_Index; U : Bits) return Bits
   with
     Pre  => U < 16 * Exact.Hidden (P),
     Post => In_Cell (P, F, U, Encode'Result)
   is
      H    : constant Bits := Exact.Hidden (P);
      Base : constant Bits := Bits (F - 1) * H;
      Raw  : Bits;
   begin
      if U > 8 * H then
         declare
            Excess : constant Bits := U - 8 * H;
            M      : constant Bits := Round_On_Grid (Excess, True);
            Pivot  : constant Bits := Base + 2 * H;
         begin
            Raw := Pivot + M;
            --  The predecessor of the first wider code is on the finer grid.
            if M = 0 then
               pragma Assert (Past_Midpoint (U, 4, 2 * H - 1));
            else
               pragma Assert (Raw - 1 - Pivot = M - 1);
            end if;
            pragma Assert (Past_Boundary (P, F, U, Raw - 1));
            pragma Assert (not Past_Boundary (P, F, U, Raw));
         end;
      else
         declare
            M : constant Bits := Round_On_Grid (U, False);
         begin
            Raw := Base + M;
            pragma Assert (M <= 2 * H);
            pragma Assert (Raw = 0 or else Past_Boundary (P, F, U, Raw - 1));
            pragma Assert (not Past_Boundary (P, F, U, Raw));
         end;
      end if;
      return Bits'Min (Raw, Infinity (P));
   end Encode;

   function In_Rounding_Cell
     (P : Precision; D : Bits; Q : Powers.Decimal_Power; Raw : Bits)
      return Boolean
   is (declare
         Z : constant Shift_Count := Leading_Zeros (D);
         G : constant Prefix_Grid := Parser_Grid (P, Q, Z);
       begin
         (if G.Shift >= 64
          then Raw = 0
          else
            In_Cell
              (P,
               G.Field,
               Full_Scale (Shift_Left (D, Z), Cached (Q), G.Shift),
               Raw)))
   with Ghost, Pre => D in 1 .. 10**18;

   procedure Midpoint_Order (U, Unit, A, B : Bits)
   with
     Ghost,
     Pre  => Unit in 4 | 8 and then A <= B and then Past_Midpoint (U, Unit, B),
     Post => Past_Midpoint (U, Unit, A)
   is
   begin
      null;
   end Midpoint_Order;

   procedure Boundary_Order (P : Precision; F : Field_Index; U, A, B : Bits)
   with
     Ghost,
     Pre  => A <= B and then Past_Boundary (P, F, U, B),
     Post => Past_Boundary (P, F, U, A)
   is
      H     : constant Bits := Exact.Hidden (P);
      Base  : constant Bits := Bits (F - 1) * H;
      Pivot : constant Bits := Base + 2 * H;
   begin
      pragma Assert (Base < Pivot);
      if A < Base then
         pragma Assert (Past_Boundary (P, F, U, A));
      elsif A < Pivot then
         if B < Pivot then
            Midpoint_Order (U, 4, A - Base, B - Base);
         else
            pragma Assert (U >= 8 * H);
            pragma Assert (A - Base < 2 * H);
            pragma Assert (U / 4 >= 2 * H);
         end if;
         pragma Assert (Past_Midpoint (U, 4, A - Base));
         pragma Assert (Past_Boundary (P, F, U, A));
      else
         pragma Assert (B >= Pivot and U >= 8 * H);
         Midpoint_Order (U - 8 * H, 8, A - Pivot, B - Pivot);
         pragma Assert (Past_Midpoint (U - 8 * H, 8, A - Pivot));
         pragma Assert (Past_Boundary (P, F, U, A));
      end if;
   end Boundary_Order;

   procedure Unique_Cell
     (P : Precision; D : Bits; Q : Powers.Decimal_Power; A, B : Bits)
   with
     Ghost,
     Pre  =>
       D in 1 .. 10**18
       and then In_Rounding_Cell (P, D, Q, A)
       and then In_Rounding_Cell (P, D, Q, B),
     Post => A = B
   is
      Z : constant Shift_Count := Leading_Zeros (D);
      G : constant Prefix_Grid := Parser_Grid (P, Q, Z);
   begin
      if G.Shift < 64 then
         declare
            U : constant Bits :=
              Full_Scale (Shift_Left (D, Z), Cached (Q), G.Shift);
         begin
            if A < B then
               Boundary_Order (P, G.Field, U, A, B - 1);
            elsif B < A then
               Boundary_Order (P, G.Field, U, B, A - 1);
            end if;
         end;
      end if;
   end Unique_Cell;

   function Pack
     (P : Precision; D : Bits; Q : Powers.Decimal_Power) return Bits
   with
     Pre  => D in 1 .. 10**18,
     Post =>
       Pack'Result <= Infinity (P)
       and then In_Rounding_Cell (P, D, Q, Pack'Result)
   is
      Z : constant Shift_Count := Leading_Zeros (D);
      G : constant Prefix_Grid := Parser_Grid (P, Q, Z);
   begin
      if G.Shift >= 64 then
         return 0;
      end if;
      declare
         X : constant Bits := Shift_Left (D, Z);
         C : constant Power := Cached (Q);
      begin
         return Encode (P, G.Field, Scale_Aligned (X, C, G.Shift));
      end;
   end Pack;

   --  A nonzero in-range prefix either establishes the result on both ends
   --  of its interval, or the full input establishes it in exact coordinates.
   function Convert_Prefix
     (P : Precision; S : String; N : Strings.Numeral) return Bits
   with
     Pre  =>
       N.Count > 0
       and then N.Order in -324 .. 308
       and then N.Lead in 1 .. 10**18 - 1
       and then N.First in S'Range
       and then N.Last in S'Range,
     Post =>
       Convert_Prefix'Result <= Infinity (P)
       and then (if not N.Tail
                 then
                   Convert_Prefix'Result
                   = Pack (P, N.Lead, N.Order - N.Count + 1))
       and then (declare
                   Q   : constant Integer := N.Order - N.Count + 1;
                   Mag : constant Bits := Convert_Prefix'Result;
                 begin
                   (In_Rounding_Cell (P, N.Lead, Q, Mag)
                    and then (not N.Tail
                              or else In_Rounding_Cell
                                        (P, N.Lead + 1, Q, Mag)))
                   or else (N.Tail
                            and then (declare
                                        V : constant Strings.Coordinate :=
                                          Strings.Coordinates (P, S, N);
                                      begin
                                        Exact.Rounded
                                          (P, V.Floor, V.Sticky, Mag))))
   is
      Q : constant Integer := N.Order - N.Count + 1;
      L : constant Bits := Pack (P, N.Lead, Q);
   begin
      if not N.Tail or else L = Pack (P, N.Lead + 1, Q) then
         return L;
      end if;
      declare
         V : constant Strings.Coordinate := Strings.Coordinates (P, S, N);
      begin
         return Exact.Round_Near (P, V.Floor, V.Sticky, L);
      end;
   end Convert_Prefix;

   function Parse (P : Precision; S : String) return Parse_Result
   with
     Refined_Post =>
       (declare
          N : constant Strings.Numeral := Strings.Scan (S);
        begin
          Parse'Result
          = (if not N.Valid
             then (Status => Invalid)
             elsif N.Count = 0 or else N.Order < -324
             then Strings.Signed_Result (P, N.Negative, 0)
             elsif N.Order > 308
             then Strings.Signed_Result (P, N.Negative, Infinity (P))
             else
               Strings.Signed_Result
                 (P, N.Negative, Convert_Prefix (P, S, N))))
   is
      N   : constant Strings.Numeral := Strings.Scan (S);
      Mag : Bits;
   begin
      if not N.Valid then
         return (Status => Invalid);
      elsif N.Count = 0 or else N.Order < -324 then
         Mag := 0;
      elsif N.Order > 308 then
         Mag := Infinity (P);
      else
         Mag := Convert_Prefix (P, S, N);
      end if;
      return Strings.Signed_Result (P, N.Negative, Mag);
   end Parse;
   type Decimal_Word is record
      Coefficient : Bits range 0 .. 10**18 - 1;
      Exponent    : Integer range -324 .. 310;
   end record;

   function Source_Ulp (P : Precision; Mag : Bits) return Binary_Exponent
   is (Integer'Max (1, Exact.Field_Of (P, Mag))
       - Bias (P)
       - Exact.Fraction_Bits (P))
   with Pre => Mag < Infinity (P), Inline;

   function Source_Skew (P : Precision; Mag : Bits) return Boolean
   is (Exact.Field_Of (P, Mag) > 1
       and then Exact.Mantissa (P, Mag) = Exact.Hidden (P))
   with Pre => Mag < Infinity (P), Inline;

   use type Exact.Big.Big_Integer;

   function On_Source_Grid
     (P : Precision; Mag : Bits; D : Decimal_Word) return Boolean
   is (declare
         U       : constant Binary_Exponent := Source_Ulp (P, Mag);
         Skew    : constant Boolean := Source_Skew (P, Mag);
         Q       : constant Powers.Decimal_Power := Cox_Power (U, Skew);
         Removed : constant Integer := D.Exponent + Q;
       begin
         D.Coefficient > 0
         and then Removed in Grids.Places_Removed
         and then Format_Proof.Inside
                    (Exact.Mantissa (P, Mag),
                     U,
                     Q,
                     Skew,
                     Exact.Words.To_Big_Integer (D.Coefficient)
                     * Exact.Big.Big_Integer'(10)**Removed))
   with Ghost, Pre => Mag in 1 .. Infinity (P) - 1;

   function Select_Decimal (P : Precision; Mag : Bits) return Decimal_Word
   with
     Pre  => Mag in 1 .. Infinity (P) - 1,
     Post => On_Source_Grid (P, Mag, Select_Decimal'Result),
     Inline_Always
   is
      pragma
        Annotate
          (GNATprove,
           Hide_Info,
           "Expression_Function_Body",
           Format_Proof.Inside);
      Mantissa   : constant Bits := Exact.Mantissa (P, Mag);
      Z          : constant Natural := Leading_Zeros (Mantissa);
      M          : constant Bits := Shift_Left (Mantissa, Z);
      Ulp        : constant Binary_Exponent := Source_Ulp (P, Mag);
      E          : constant Integer := Ulp - Z;
      Skew       : constant Boolean := Source_Skew (P, Mag);
      Q          : constant Powers.Decimal_Power := Cox_Power (Ulp, Skew);
      S          : constant Natural := -(E + Log2_Pow10 (Q) + 3);
      C          : constant Power := Cached (Q);
      Half       : constant Bits := Shift_Left (Bits'(1), Z - 1);
      Odd        : constant Bits := Mantissa mod 2;
      Left       : constant Bits := M - (if Skew then Half / 2 else Half);
      Right      : constant Bits := M + Half;
      --  The exact-power certificate covers these aligned endpoints.
      pragma Assert (Left mod 512 = 0 and M mod 512 = 0 and Right mod 512 = 0);
      pragma Assert (Left < M);
      Lower_Code : constant Bits := Scale_Aligned (Left, C, S);
      Lo         : constant Bits := Lower (Lower_Code, Odd);
      Upper_Code : constant Bits := Scale_Aligned (Right, C, S);
      Hi         : constant Bits := Upper (Upper_Code, Odd);
   begin
      pragma Assert (Z >= 11);
      pragma Assert (S >= 5);
      pragma Assert (Upper_Code <= (Shift_Right (Bits'Last, S) or 1));
      pragma Assert (Upper_Code <= 2**59 - 1);
      pragma Assert (Lower_Code <= Bits'Last - 4);
      Upper_Endpoint (Mantissa, Z);
      pragma Assert (M < Right);
      Scale_Proof.Exact_Scale (Left, Q, S);
      Scale_Proof.Exact_Scale (Right, Q, S);
      Format_Proof.Check_Window
        (Mantissa,
         Left,
         Right,
         Lower_Code,
         Upper_Code,
         Lo,
         Hi,
         Ulp,
         Q,
         Z,
         S,
         Skew);
      Format_Proof.Window_Endpoints (Mantissa, Lo, Hi, Ulp, Q, Skew);
      declare
         Choice : constant Grids.Choice := Choose (Lo, Hi, M, C, S);
      begin
         Grids.Lift_Choice (Window_Of (Lo, Hi, Full_Scale (M, C, S)), Choice);
         Format_Proof.Interior
           (Mantissa,
            Ulp,
            Q,
            Skew,
            Exact.Words.To_Big_Integer (Lo),
            Exact.Words.To_Big_Integer (Choice.Coefficient)
            * Exact.Big.Big_Integer'(10)**Choice.Removed,
            Exact.Words.To_Big_Integer (Hi));
         return (Choice.Coefficient, -Q + Choice.Removed);
      end;
   end Select_Decimal;

   function Word_Result (P : Precision; C : Bits; K : Integer) return Bits
   is (declare
         E : constant Integer := K + (Strings.Word_Length (C) - 1);
       begin
         (if E < -324
          then 0
          elsif E > 308
          then Infinity (P)
          else Pack (P, C, K)))
   with
     Ghost,
     Pre  => C in 1 .. 10**18 - 1 and then K in -341 .. 310,
     Post => Word_Result'Result <= Infinity (P);

   --  Reduce parsing the rendered word to the numerical rounding operation.
   procedure Parse_Image
     (P : Precision; Negative : Boolean; C : Bits; K : Integer; S : String)
   with
     Ghost,
     Pre  =>
       C in 1 .. 10**18 - 1
       and then K in -341 .. 310
       and then Strings.Word_Fields (S, Negative, C, K),
     Post =>
       Parse (P, S)
       = Strings.Signed_Result (P, Negative, Word_Result (P, C, K))
   is
   begin
      Strings.Recover_Image (Negative, C, K, S);
   end Parse_Image;
   function Magnitude (P : Precision; Raw : Bits) return Bits
   is (if Raw >= Sign_Bit (P) then Raw - Sign_Bit (P) else Raw);

   function Selected_Cell
     (P : Precision; D : Decimal_Word; Mag : Bits) return Boolean
   is (D.Coefficient > 0
       and then D.Exponent + (Strings.Word_Length (D.Coefficient) - 1)
                in -324 .. 308
       and then In_Rounding_Cell (P, D.Coefficient, D.Exponent, Mag))
   with Ghost;

   procedure Length_Bound (C : Bits; Limit, Length : Positive)
   with
     Ghost,
     Pre                =>
       C > 0
       and then Limit <= 20
       and then Length = Strings.Word_Length (C, Limit),
     Post               =>
       Exact.Big.Big_Integer'(10)**(Length - 1)
       <= Exact.Words.To_Big_Integer (C),
     Subprogram_Variant => (Decreases => Limit)
   is
   begin
      if C >= 10 and then Limit > 1 then
         declare
            L : constant Positive := Strings.Word_Length (C / 10, Limit - 1);
         begin
            Length_Bound (C / 10, Limit - 1, L);
            pragma
              Assert
                (Exact.Big.Big_Integer'(10)**(L - 1)
                   <= Exact.Words.To_Big_Integer (C / 10));
            pragma Assert (Length = L + 1 and then Length - 1 = L);
            pragma
              Assert
                (Exact.Big.Big_Integer'(10)**L
                   = 10 * Exact.Big.Big_Integer'(10)**(L - 1));
            pragma
              Assert
                (10 * Exact.Words.To_Big_Integer (C / 10)
                   <= Exact.Words.To_Big_Integer (C));
            pragma
              Assert
                (Exact.Big.Big_Integer'(10)**L
                   <= Exact.Words.To_Big_Integer (C));
            pragma
              Assert_And_Cut
                (Exact.Big.Big_Integer'(10)**(Length - 1)
                   <= Exact.Words.To_Big_Integer (C));
         end;
      else
         pragma Assert (Length = 1);
         pragma Assert (Exact.Words.To_Big_Integer (C) >= 1);
         pragma
           Assert_And_Cut
             (Exact.Big.Big_Integer'(10)**(Length - 1)
                <= Exact.Words.To_Big_Integer (C));
      end if;
   end Length_Bound;

   --  Coq compares the selected decimal with the two parser midpoints,
   --  using the actual significand, exponent, endpoint ownership and word.
   procedure Grid_Recovery
     (P                        : Precision;
      Mag, Mant, C, Norm, Word : Bits;
      SF, PF                   : Field_Index;
      U                        : Binary_Exponent;
      Q, K                     : Powers.Decimal_Power;
      R                        : Grids.Places_Removed;
      Z                        : Shift_Count;
      S                        : Natural;
      Len                      : Positive;
      Skew, Recovered          : Boolean)
   with
     Ghost,
     Pre  =>
       Mag in 1 .. Infinity (P) - 1
       and then Mant in 1 .. 2 * Exact.Hidden (P) - 1
       and then (if SF > 1 then Mant >= Exact.Hidden (P))
       and then Mag = Bits (SF - 1) * Exact.Hidden (P) + Mant
       and then Skew = (SF > 1 and then Mant = Exact.Hidden (P))
       and then U = SF - Bias (P) - Exact.Fraction_Bits (P)
       and then Q = Cox_Power (U, Skew)
       and then K = R - Q
       and then K >= -324
       and then C in 1 .. 10**18 - 1
       and then Len <= 20
       and then Exact.Big.Big_Integer'(10)**(Len - 1)
                <= Exact.Words.To_Big_Integer (C)
       and then Format_Proof.Inside
                  (Mant,
                   U,
                   Q,
                   Skew,
                   Exact.Words.To_Big_Integer (C)
                   * Exact.Big.Big_Integer'(10)**R)
       and then Norm >= 2**63
       and then Norm = Shift_Left (C, Z)
       and then Shift_Right (Norm, Z) = C
       and then S
                = Z
                  - (Exact.Fraction_Bits (P) + Bias (P) - PF)
                  - Log2_Pow10 (K)
                  - 3
       and then S >= 60 - Exact.Fraction_Bits (P)
       and then (if PF > 1 then S = 60 - Exact.Fraction_Bits (P))
       and then (if S < 64
                 then
                   Exact.Words.To_Big_Integer (Word)
                   = Cache_Math.Code (Norm, K, S))
       and then Recovered
                = (K + (Len - 1) in -324 .. 308
                   and then S < 64
                   and then Past_Boundary (P, PF, Word, Mag - 1)
                   and then not Past_Boundary (P, PF, Word, Mag)),
     Post => Recovered
   is
   begin
      null;
   end Grid_Recovery;

   procedure Source_Fields
     (P : Precision; Mag : Bits; F : Field_Index; M : Bits)
   with
     Ghost,
     Pre  =>
       Mag in 1 .. Infinity (P) - 1
       and then F = Integer'Max (1, Exact.Field_Of (P, Mag))
       and then M = Exact.Mantissa (P, Mag),
     Post =>
       (if F > 1 then M >= Exact.Hidden (P))
       and then Mag = Bits (F - 1) * Exact.Hidden (P) + M
   is
      H : constant Bits := Exact.Hidden (P);
   begin
      pragma Assert (Bits (Exact.Field_Of (P, Mag)) = Mag / H);
      if Mag >= H then
         pragma Assert (M = Mag mod H + H);
         pragma Assert (Bits (F - 1) = Mag / H - 1);
         pragma Assert (Mag = (Mag / H) * H + Mag mod H);
         pragma Assert ((Bits (F - 1) * H + M) = (Mag / H) * H + Mag mod H);
      else
         pragma Assert (F = 1);
         pragma Assert (M = Mag);
      end if;
   end Source_Fields;

   procedure Aligned_Prefix (C : Bits; Z : Shift_Count)
   with Ghost, Pre => Z >= 4, Post => Shift_Left (C, Z) mod 16 = 0
   is
   begin
      null;
   end Aligned_Prefix;

   --  Instantiate the numerical theorem on the same normalized prefix and
   --  field that Pack uses when parsing the rendered coefficient.
   procedure Check_Selected (P : Precision; Mag : Bits; D : Decimal_Word)
   with
     Ghost,
     Pre  => Mag in 1 .. Infinity (P) - 1 and then On_Source_Grid (P, Mag, D),
     Post => Selected_Cell (P, D, Mag)
   is
      pragma
        Annotate
          (GNATprove,
           Hide_Info,
           "Expression_Function_Body",
           Format_Proof.Inside);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Past_Boundary);
      SF   : constant Field_Index := Integer'Max (1, Exact.Field_Of (P, Mag));
      Mant : constant Bits := Exact.Mantissa (P, Mag);
      C    : constant Bits := D.Coefficient;
      Z    : constant Shift_Count := Leading_Zeros (C);
      X    : constant Bits := Shift_Left (C, Z);
      K    : constant Powers.Decimal_Power := D.Exponent;
      G    : constant Prefix_Grid := Parser_Grid (P, K, Z);
      U    : constant Binary_Exponent := Source_Ulp (P, Mag);
      Skew : constant Boolean := Source_Skew (P, Mag);
      Q    : constant Powers.Decimal_Power := Cox_Power (U, Skew);
      Len  : constant Positive := Strings.Word_Length (C);
      Word : constant Bits :=
        (if G.Shift < 64 then Full_Scale (X, Cached (K), G.Shift) else 0);
   begin
      Source_Fields (P, Mag, SF, Mant);
      Length_Bound (C, 20, Len);
      if G.Shift < 64 then
         pragma Assert (Z >= 4);
         Aligned_Prefix (C, Z);
         Scale_Proof.Exact_Scale (X, K, G.Shift);
         pragma
           Assert
             (Exact.Words.To_Big_Integer (Word)
                = Cache_Math.Code (X, K, G.Shift));
      end if;
      pragma Assert (Mant in 1 .. 2 * Exact.Hidden (P) - 1);
      pragma Assert (if SF > 1 then Mant >= Exact.Hidden (P));
      pragma Assert (Mag = Bits (SF - 1) * Exact.Hidden (P) + Mant);
      pragma Assert (Skew = (SF > 1 and then Mant = Exact.Hidden (P)));
      pragma Assert (U = SF - Bias (P) - Exact.Fraction_Bits (P));
      pragma
        Assert
          (G.Shift
             = Z
               - (Exact.Fraction_Bits (P) + Bias (P) - G.Field)
               - Log2_Pow10 (K)
               - 3);
      pragma Assert (G.Shift >= 60 - Exact.Fraction_Bits (P));
      pragma
        Assert (if G.Field > 1 then G.Shift = 60 - Exact.Fraction_Bits (P));
      Grid_Recovery
        (P,
         Mag,
         Mant,
         C,
         X,
         Word,
         SF,
         G.Field,
         U,
         Q,
         K,
         K + Q,
         Z,
         G.Shift,
         Len,
         Skew,
         K + (Len - 1) in -324 .. 308
         and then G.Shift < 64
         and then Past_Boundary (P, G.Field, Word, Mag - 1)
         and then not Past_Boundary (P, G.Field, Word, Mag));
      pragma Assert (G.Shift < 64);
      pragma Assert (In_Cell (P, G.Field, Word, Mag));
      pragma Assert (In_Rounding_Cell (P, C, K, Mag));
   end Check_Selected;

   function Numerical_Recovery (P : Precision; Raw : Bits) return Boolean
   is (Magnitude (P, Raw) = 0
       or else Selected_Cell
                 (P,
                  Select_Decimal (P, Magnitude (P, Raw)),
                  Magnitude (P, Raw)));

   procedure Prove_Recovery (P : Precision; Raw : Bits; D : Decimal_Word)
   with
     Ghost,
     Pre  =>
       Is_Finite (P, Raw)
       and then Magnitude (P, Raw) > 0
       and then D = Select_Decimal (P, Magnitude (P, Raw))
       and then D.Coefficient > 0,
     Post => Word_Result (P, D.Coefficient, D.Exponent) = Magnitude (P, Raw)
   is
   begin
      Check_Selected (P, Magnitude (P, Raw), D);
      Unique_Cell
        (P,
         D.Coefficient,
         D.Exponent,
         Magnitude (P, Raw),
         Pack (P, D.Coefficient, D.Exponent));
   end Prove_Recovery;

   function Format (P : Precision; Raw : Bits) return String is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Syntax.Valid);
      Negative : constant Boolean := Raw >= Sign_Bit (P);
      Mag      : constant Bits := Magnitude (P, Raw);
   begin
      if Mag = 0 then
         declare
            S : constant String := Strings.Zero_Image (Negative);
         begin
            pragma Assert (Syntax.Zero_Mantissa (S));
            pragma Assert (Parse (P, S) = (Ok, Raw));
            return S;
         end;
      end if;
      declare
         D : constant Decimal_Word := Select_Decimal (P, Mag);
      begin
         declare
            S : constant String :=
              Strings.Scientific
                (Negative, Strings.Decimal_Digits (D.Coefficient), D.Exponent)
            with Ghost;
         begin
            Parse_Image (P, Negative, D.Coefficient, D.Exponent, S);
            Prove_Recovery (P, Raw, D);
            pragma Assert (Parse (P, S) = (Ok, Raw));
            return
              Strings.Scientific
                (Negative, Strings.Decimal_Digits (D.Coefficient), D.Exponent);
         end;
      end;
   end Format;
end Float_Text.Unrounded;
