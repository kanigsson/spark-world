with Ada.Numerics.Big_Numbers.Big_Integers;

private package Float_Text.Arithmetic
  with SPARK_Mode, Always_Terminates
is
   use Ada.Numerics.Big_Numbers.Big_Integers;

   procedure Product_Bounds
     (A, B, Min_A, Max_A, Min_B, Max_B : Valid_Big_Integer)
   with
     Ghost,
     Pre  =>
       0 <= Min_A
       and Min_A <= A
       and A <= Max_A
       and 0 <= Min_B
       and Min_B <= B
       and B <= Max_B,
     Post => Min_A * Min_B <= A * B and A * B <= Max_A * Max_B;

   procedure Power_Order (A, B : Valid_Big_Integer; N : Natural)
   with
     Ghost,
     Pre                => 0 < A and A <= B,
     Post               => A**N <= B**N,
     Subprogram_Variant => (Decreases => N);

   procedure Octets (N : Natural)
   with
     Ghost,
     Pre                => N <= Natural'Last / 3,
     Post               => Big_Integer'(2)**(3 * N) = Big_Integer'(8)**N,
     Subprogram_Variant => (Decreases => N);

   procedure Join (A, B : Natural)
   with
     Ghost,
     Pre  => A <= Natural'Last - B,
     Post =>
       Big_Integer'(10)**A * Big_Integer'(10)**B = Big_Integer'(10)**(A + B);

   procedure Nonnegative_Quotient (A, B : Valid_Big_Integer)
   with Ghost, Pre => A >= 0 and B > 0, Post => A / B >= 0;

   type Limits is array (Natural range 0 .. 18) of Bits;
   Bound : constant Limits :=
     [1,
      10,
      10**2,
      10**3,
      10**4,
      10**5,
      10**6,
      10**7,
      10**8,
      10**9,
      10**10,
      10**11,
      10**12,
      10**13,
      10**14,
      10**15,
      10**16,
      10**17,
      10**18];
   procedure Next_Bound (J : Natural)
   with
     Ghost,
     Pre  => J < 18,
     Post =>
       Bound (J + 1) = 10 * Bound (J)
       and Bound (J) <= 10**17
       and Bound (J + 1) / 10 = Bound (J);
end Float_Text.Arithmetic;
