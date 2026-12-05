with Float_Text.Cache_Math;
with Float_Text.Exponents;
with Float_Text.Powers;
with Float_Text.Scaling;

private package Float_Text.Format_Proof
  with SPARK_Mode, Ghost
is
   use Cache_Math.Big;

   function Width_Digit (Skew : Boolean) return Valid_Big_Integer
   is (if Skew then 1 else 2);

   --  Compare a selected integer on the formatter grid with both binary
   --  midpoints. The parity of the source determines ownership at equality.
   function Inside
     (M    : Bits;
      U    : Exponents.Binary_Exponent;
      Q    : Powers.Decimal_Power;
      Skew : Boolean;
      Y    : Valid_Big_Integer) return Boolean
   is (declare
         V     : constant Big_Integer :=
           4 * Cache_Math.Words.To_Big_Integer (M);
         N     : constant Big_Integer := Cache_Math.Numerator (Q);
         L     : constant Big_Integer := (V - Width_Digit (Skew)) * N;
         H     : constant Big_Integer := (V + 2) * N;
         Point : constant Big_Integer :=
           Y
           * 8
           * Big_Integer'(2)
             **Integer'Max (0, 126 - U - Cache_Math.Binary_Log (Q))
           * Cache_Math.Denominator (Q);
       begin
         (if M mod 2 = 0
          then L <= Point and Point <= H
          else L < Point and Point < H));

   function Window_Errors
     (M, Lo, Hi : Bits;
      U         : Exponents.Binary_Exponent;
      Q         : Powers.Decimal_Power;
      Skew      : Boolean) return Natural
   is (Boolean'Pos (Lo not in 1 .. Hi)
       + Boolean'Pos
           (not Inside (M, U, Q, Skew, Cache_Math.Words.To_Big_Integer (Lo)))
       + Boolean'Pos
           (not Inside (M, U, Q, Skew, Cache_Math.Words.To_Big_Integer (Hi))));

   procedure Check_Window
     (M, Left, Right, L_Code, H_Code, Lo, Hi : Bits;
      U                                      : Exponents.Binary_Exponent;
      Q                                      : Powers.Decimal_Power;
      Z, S                                   : Scaling.Shift_Count;
      Skew                                   : Boolean)
   with
     Pre  =>
       M > 0
       and then Z >= 2
       and then Q = Exponents.Cox_Power (U, Skew)
       and then S = Z - U - Exponents.Log2_Pow10 (Q) - 3
       and then 126 - U - Exponents.Log2_Pow10 (Q) >= 0
       and then Interfaces.Shift_Right (Interfaces.Shift_Left (M, Z), Z) = M
       and then Left
                = Interfaces.Shift_Left (M, Z)
                  - (if Skew
                     then Interfaces.Shift_Left (Bits'(1), Z - 1) / 2
                     else Interfaces.Shift_Left (Bits'(1), Z - 1))
       and then Right
                = Interfaces.Shift_Left (M, Z)
                  + Interfaces.Shift_Left (Bits'(1), Z - 1)
       and then Right > Interfaces.Shift_Left (M, Z)
       and then Cache_Math.Words.To_Big_Integer (L_Code)
                = Cache_Math.Code (Left, Q, S)
       and then Cache_Math.Words.To_Big_Integer (H_Code)
                = Cache_Math.Code (Right, Q, S)
       and then L_Code <= Bits'Last - 4
       and then Lo = (L_Code + 3 + (M mod 2)) / 4
       and then Hi = (if H_Code < M mod 2 then 0 else (H_Code - M mod 2) / 4),
     Post => Window_Errors (M, Lo, Hi, U, Q, Skew) < 1;
   procedure Window_Endpoints
     (M, Lo, Hi : Bits;
      U         : Exponents.Binary_Exponent;
      Q         : Powers.Decimal_Power;
      Skew      : Boolean)
   with
     Pre  => Window_Errors (M, Lo, Hi, U, Q, Skew) < 1,
     Post =>
       Lo in 1 .. Hi
       and then Inside (M, U, Q, Skew, Cache_Math.Words.To_Big_Integer (Lo))
       and then Inside (M, U, Q, Skew, Cache_Math.Words.To_Big_Integer (Hi));
   procedure Interior
     (M         : Bits;
      U         : Exponents.Binary_Exponent;
      Q         : Powers.Decimal_Power;
      Skew      : Boolean;
      Lo, Y, Hi : Valid_Big_Integer)
   with
     Pre  =>
       Lo <= Y
       and then Y <= Hi
       and then Inside (M, U, Q, Skew, Lo)
       and then Inside (M, U, Q, Skew, Hi),
     Post => Inside (M, U, Q, Skew, Y);
end Float_Text.Format_Proof;
