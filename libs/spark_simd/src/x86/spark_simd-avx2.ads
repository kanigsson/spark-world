with Ada.Unchecked_Conversion;
with SPARK_SIMD.SSE; use SPARK_SIMD.SSE;
with Interfaces;     use Interfaces;

package SPARK_SIMD.AVX2
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Half is Integer range 0 .. 1;
   type Pair is array (Half) of Bytes with Alignment => 32, Convention => C;
   Empty : constant Pair := (others => (others => 0));

   subtype Chunk is String (1 .. 32);
   function Load (X : Chunk) return Pair
   with
     Inline_Always,
     Post =>
       (for all I in Lane =>
          Load'Result (0) (I) = Character'Pos (X (I + 1))
          and Load'Result (1) (I) = Character'Pos (X (I + 17)));
   function Store (X : Pair) return Chunk
   with
     Inline_Always,
     Post =>
       (for all I in Lane =>
          Character'Pos (Store'Result (I + 1)) = Integer (X (0) (I))
          and Character'Pos (Store'Result (I + 17)) = Integer (X (1) (I)));

   --  Hold a loop accumulator in a native register across iterations.
   type Register is private;
   function Value (X : Register) return Pair
   with Inline_Always;
   function Hold (X : Pair) return Register
   with Inline_Always, Post => Value (Hold'Result) = X;

   function Test_Zero (X, Y : Pair) return Integer
   with
     Inline_Always,
     Global => null,
     Post   =>
       Test_Zero'Result
       = (if (for all H in Half =>
                (for all I in Lane => (X (H) (I) and Y (H) (I)) = 0))
          then 1
          else 0);
   function "and" (X, Y : Pair) return Pair
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all H in Half =>
          (for all I in Lane =>
             "and"'Result (H) (I) = (X (H) (I) and Y (H) (I))));
   function "or" (X, Y : Pair) return Pair
   with
     Inline_Always,
     Post =>
       (for all H in Half =>
          (for all I in Lane =>
             "or"'Result (H) (I) = (X (H) (I) or Y (H) (I))))
       and (("or"'Result = Empty) = (X = Empty and Y = Empty));
   function "xor" (X, Y : Pair) return Pair
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all H in Half =>
          (for all I in Lane =>
             "xor"'Result (H) (I) = (X (H) (I) xor Y (H) (I))));
   function Saturating_Sub (X, Y : Pair) return Pair
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all H in Half =>
          (for all I in Lane =>
             Saturating_Sub'Result (H) (I)
             = (if X (H) (I) > Y (H) (I) then X (H) (I) - Y (H) (I) else 0)));
   function Shuffle (X, Y : Pair) return Pair
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all H in Half =>
          (for all I in Lane =>
             Shuffle'Result (H) (I)
             = (if Y (H) (I) >= 128
                then 0
                else X (H) (Integer (Y (H) (I)) mod 16))));
   --  Logical shift within each 16-bit little-endian word.
   function Right (X : Pair; N : Integer) return Pair
   with
     Pre    => N in 0 .. 15,
     Inline_Always,
     Global => null,
     Post   =>
       (for all H in Half =>
          (for all I in Words'Range =>
             Word_At (Right'Result (H), I)
             = Shift_Right (Word_At (X (H), I), Natural (N))));

   --  VPERM2I128 selects halves 1 and 2 from [Prev, X]. VPALIGNR
   --  and VPSHUFB operate independently within each 128-bit half.
   function Bridge (Prev, X : Pair) return Pair
   with
     Inline_Always,
     Global => null,
     Post   => Bridge'Result = (Prev (1), X (0));
   --  For a contiguous byte stream pass Bridge (Prev, X) as Prior.
   function Previous (X, Prior : Pair; Count : Lookback) return Pair
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all H in Half =>
          (for all I in Lane =>
             Previous'Result (H) (I)
             = (if I < Count
                then Prior (H) (16 + I - Count)
                else X (H) (I - Count))));

   --  Reduce a 256-bit mask to 128 bits without losing a set bit.
   function Fold_Or (X : Pair) return Bytes
   with
     Inline_Always,
     Post =>
       (for all I in Lane => Fold_Or'Result (I) = (X (0) (I) or X (1) (I)))
       and ((Fold_Or'Result = Zero) = (X = Empty));

   --  Shift each byte separately, without bits from the adjacent byte.
   function High_Nibbles (X : Pair) return Pair
   with
     Inline_Always,
     Post =>
       (for all H in Half =>
          (for all I in Lane =>
             High_Nibbles'Result (H) (I) = Shift_Right (X (H) (I), 4)));

private
   type Register is array (0 .. 3) of Integer_64
   with Alignment => 32, Convention => C;
   pragma Machine_Attribute (Register, "vector_type");
   type Octet_Vector is array (0 .. 31) of Integer_8
   with Alignment => 32, Convention => C;
   pragma Machine_Attribute (Octet_Vector, "vector_type");
   type Word_Vector is array (0 .. 15) of Integer_16
   with Alignment => 32, Convention => C;
   pragma Machine_Attribute (Word_Vector, "vector_type");

   function View is new Ada.Unchecked_Conversion (Register, Pair);
   function View is new Ada.Unchecked_Conversion (Octet_Vector, Pair);
   function View is new Ada.Unchecked_Conversion (Word_Vector, Pair);
   function Convert is new Ada.Unchecked_Conversion (Pair, Register);
   function Convert is new Ada.Unchecked_Conversion (Pair, Octet_Vector);
   function Convert is new Ada.Unchecked_Conversion (Pair, Word_Vector);

   function Value (X : Register) return Pair
   is (View (X));

   function Hold (X : Pair) return Register
   is (Convert (X));
   function O (X : Pair) return Octet_Vector
   is (Convert (X))
   with Inline_Always, Post => View (O'Result) = X;
   function W (X : Pair) return Word_Vector
   is (Convert (X))
   with Inline_Always, Post => View (W'Result) = X;

   package HW is
      function Test_Zero (X, Y : Register) return Integer
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_ptestz256";
      function Bit_And (X, Y : Register) return Register
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_andsi256";
      function Bit_Or (X, Y : Register) return Register
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_por256";
      function Bit_Xor (X, Y : Register) return Register
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_pxor256";
      function Sub (X, Y : Octet_Vector) return Octet_Vector
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_psubusb256";
      function Shuffle (X, Y : Octet_Vector) return Octet_Vector
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_pshufb256";
      function Right (X : Word_Vector; N : Integer) return Word_Vector
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_psrlwi256";
      function Permute (X, Y : Register; N : Integer) return Register
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_permti256";
      function Align (X, Y : Register; N : Integer) return Register
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_palignr256";
   end HW;

   function Test_Zero (X, Y : Pair) return Integer
   is (HW.Test_Zero (Hold (X), Hold (Y)))
   with SPARK_Mode => Off;

   function "and" (X, Y : Pair) return Pair
   is (View (HW.Bit_And (Hold (X), Hold (Y))))
   with SPARK_Mode => Off;
   function Bit_Or (X, Y : Pair) return Pair
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all H in Half =>
          (for all I in Lane =>
             Bit_Or'Result (H) (I) = (X (H) (I) or Y (H) (I))));
   function Bit_Or (X, Y : Pair) return Pair
   is (View (HW.Bit_Or (Hold (X), Hold (Y))))
   with SPARK_Mode => Off;
   function "xor" (X, Y : Pair) return Pair
   is (View (HW.Bit_Xor (Hold (X), Hold (Y))))
   with SPARK_Mode => Off;
   function Saturating_Sub (X, Y : Pair) return Pair
   is (View (HW.Sub (O (X), O (Y))))
   with SPARK_Mode => Off;
   function Shuffle (X, Y : Pair) return Pair
   is (View (HW.Shuffle (O (X), O (Y))))
   with SPARK_Mode => Off;
   function Right (X : Pair; N : Integer) return Pair
   is (View (HW.Right (W (X), N)))
   with SPARK_Mode => Off;
   function Bridge (Prev, X : Pair) return Pair
   is (View (HW.Permute (Hold (Prev), Hold (X), 16#21#)))
   with SPARK_Mode => Off;
   --  GCC specifies the immediate in bits.
   function Previous (X, Prior : Pair; Count : Lookback) return Pair
   is (case Count is
         when 1 => View (HW.Align (Hold (X), Hold (Prior), 120)),
         when 2 => View (HW.Align (Hold (X), Hold (Prior), 112)),
         when 3 => View (HW.Align (Hold (X), Hold (Prior), 104)))
   with SPARK_Mode => Off;
end SPARK_SIMD.AVX2;
