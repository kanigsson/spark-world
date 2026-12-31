with Ada.Unchecked_Conversion;
with Interfaces; use Interfaces;

package SPARK_SIMD.SSE
  with Pure, SPARK_Mode, Always_Terminates
is
   --  Keep ordinary arrays here. GNAT can miscompile a nonstatic
   --  (others => Value) aggregate of a vector_type (see Vector_Checks).
   type Bytes is array (0 .. 15) of Unsigned_8
   with Alignment => 16, Convention => C;
   type Words is array (0 .. 7) of Unsigned_16
   with Alignment => 16, Convention => C;

   subtype Octets is String (1 .. 16);
   subtype Units is Wide_String (1 .. 8);

   subtype Lane is Natural range 0 .. 15;
   --  x86 stores the low byte of each word first.
   function Word_At (X : Bytes; I : Natural) return Unsigned_16
   is (Unsigned_16 (X (2 * I)) or Shift_Left (Unsigned_16 (X (2 * I + 1)), 8))
   with Ghost, Pre => I in Words'Range;

   function Load (X : Octets) return Bytes
   with
     Inline_Always,
     Post =>
       (for all I in Lane => Load'Result (I) = Character'Pos (X (I + 1)));
   function Store (X : Bytes) return Octets
   with
     Inline_Always,
     Post =>
       (for all I in Lane =>
          Character'Pos (Store'Result (I + 1)) = Integer (X (I)));
   function Load (X : Units) return Bytes
   with
     Inline_Always,
     Post =>
       (for all I in Words'Range =>
          Word_At (Load'Result, I) = Wide_Character'Pos (X (I + 1)));
   function Store (X : Bytes) return Units
   with
     Inline_Always,
     Post =>
       (for all I in Words'Range =>
          Wide_Character'Pos (Store'Result (I + 1)) = Word_At (X, I));

   --  Reinterpret the same bits as words (W) or bytes (B).
   function W (X : Bytes) return Words
   with
     Inline_Always,
     Post => (for all I in Words'Range => W'Result (I) = Word_At (X, I));
   function B (X : Words) return Bytes
   with
     Inline_Always,
     Post => (for all I in Words'Range => Word_At (B'Result, I) = X (I));

   Zero : constant Bytes := (others => 0);

   --  PACKSSWB clamps signed 16-bit lanes to -128 .. 127.
   function Saturated (V : Unsigned_16) return Unsigned_8
   is (case V is
         when 128 .. 32767   => 127,
         when 32768 .. 65407 => 128,
         when others         => Unsigned_8'Mod (V))
   with Ghost;

   --  These are the contracts assumed for the x86 instructions.
   --  Greater and Above compare signed lanes. XOR with the sign bit
   --  turns signed order into unsigned order.
   function Shuffle (X, Y : Bytes) return Bytes
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in Lane =>
          Shuffle'Result (I)
          = (if Y (I) >= 128 then 0 else X (Integer (Y (I)) mod 16)));
   --  Bit I of the mask is the most significant bit of byte I.
   function Mask (X : Bytes) return Integer
   with
     Inline_Always,
     Global => null,
     Post   =>
       Mask'Result in 0 .. 65535
       and then (for all I in Lane =>
                   ((Unsigned_16 (Mask'Result) and Shift_Left (1, I)) /= 0)
                   = (X (I) >= 128));
   function Greater (X, Y : Bytes) return Bytes
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in Bytes'Range =>
          Greater'Result (I)
          = (if (X (I) xor 128) > (Y (I) xor 128) then 16#FF# else 0));
   function Saturating_Sub (X, Y : Bytes) return Bytes
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in Lane =>
          Saturating_Sub'Result (I)
          = (if X (I) > Y (I) then X (I) - Y (I) else 0));
   function Equal (X, Y : Words) return Words
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in Words'Range =>
          Equal'Result (I) = (if X (I) = Y (I) then 16#FFFF# else 0));
   function Zip_Low (X, Y : Words) return Words
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in 0 .. 3 =>
          Zip_Low'Result (2 * I) = X (I)
          and Zip_Low'Result (2 * I + 1) = Y (I));
   function Zip_High (X, Y : Words) return Words
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in 0 .. 3 =>
          Zip_High'Result (2 * I) = X (I + 4)
          and Zip_High'Result (2 * I + 1) = Y (I + 4));
   function Above (X, Y : Words) return Words
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in Words'Range =>
          Above'Result (I)
          = (if (X (I) xor 32768) > (Y (I) xor 32768) then 16#FFFF# else 0));
   function Pack (X, Y : Words) return Bytes
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in Words'Range =>
          Pack'Result (I) = Saturated (X (I))
          and Pack'Result (8 + I) = Saturated (Y (I)));
   function Left (X : Words; N : Integer) return Words
   with
     Inline_Always,
     Global => null,
     Pre    => N in 0 .. 15,
     Post   =>
       (for all I in Words'Range =>
          Left'Result (I) = Shift_Left (X (I), Natural (N)));
   function Right (X : Words; N : Integer) return Words
   with
     Inline_Always,
     Global => null,
     Pre    => N in 0 .. 15,
     Post   =>
       (for all I in Words'Range =>
          Right'Result (I) = Shift_Right (X (I), Natural (N)));

   --  Proved byte operations built on the instruction contracts.
   function "and" (X, Y : Bytes) return Bytes
   with
     Inline_Always,
     Post => (for all I in Lane => "and"'Result (I) = (X (I) and Y (I)));
   function "or" (X, Y : Bytes) return Bytes
   with
     Inline_Always,
     Post =>
       (for all I in Lane => "or"'Result (I) = (X (I) or Y (I)))
       and (("or"'Result = Zero) = (X = Zero and Y = Zero));
   function "xor" (X, Y : Bytes) return Bytes
   with
     Inline_Always,
     Post => (for all I in Lane => "xor"'Result (I) = (X (I) xor Y (I)));
   function All_Zero (X : Bytes) return Boolean
   with Inline_Always, Post => All_Zero'Result = (X = Zero);

   subtype Lookback is Positive range 1 .. 3;
   function Previous (X, Prev : Bytes; Count : Lookback) return Bytes
   with
     Inline_Always,
     Post =>
       (for all I in Lane =>
          Previous'Result (I)
          = (if I < Count then Prev (16 + I - Count) else X (I - Count)));

   --  Select the low byte of each Low word and the high byte of
   --  the corresponding High word.
   function Blend_Bytes (Low, High : Words) return Bytes
   with
     Inline_Always,
     Post =>
       (for all I in Words'Range =>
          Word_At (Blend_Bytes'Result, I)
          = ((Low (I) and 255) or (High (I) and 16#FF00#)));

   --  Shift each byte separately, without bits from the adjacent byte.
   function High_Nibbles (X : Bytes) return Bytes
   with
     Inline_Always,
     Post =>
       (for all I in Lane => High_Nibbles'Result (I) = Shift_Right (X (I), 4));

private
   type Longs is array (0 .. 1) of Integer_64
   with Alignment => 16, Convention => C;
   pragma Machine_Attribute (Longs, "vector_type");

   --  The two 64-bit lanes are opaque carriers. Clients only observe
   --  their byte view. L preserves that view exactly.
   function B is new Ada.Unchecked_Conversion (Longs, Bytes);
   function L (X : Bytes) return Longs
   with Inline_Always, Post => B (L'Result) = X;

   function Bit_And (X, Y : Longs) return Longs
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in Lane =>
          B (Bit_And'Result) (I) = (B (X) (I) and B (Y) (I)));
   function Bit_Or (X, Y : Longs) return Longs
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in Lane => B (Bit_Or'Result) (I) = (B (X) (I) or B (Y) (I)));
   function Bit_Xor (X, Y : Longs) return Longs
   with
     Inline_Always,
     Global => null,
     Post   =>
       (for all I in Lane =>
          B (Bit_Xor'Result) (I) = (B (X) (I) xor B (Y) (I)));
   function Test_Zero (X, Y : Longs) return Integer
   with
     Inline_Always,
     Global => null,
     Post   =>
       Test_Zero'Result
       = (if (for all I in Lane => (B (X) (I) and B (Y) (I)) = 0)
          then 1
          else 0);
   --  GCC takes PALIGNR offsets in bits. Previous uses three offsets.
   function Align (X, Y : Longs; N : Integer) return Longs
   with
     Inline_Always,
     Global => null,
     Pre    => N in 104 | 112 | 120,
     Post   =>
       (for all I in Lane =>
          B (Align'Result) (I)
          = (if I + N / 8 < 16
             then B (Y) (I + N / 8)
             else B (X) (I + N / 8 - 16)));

   --  A contract directly on a GNAT intrinsic introduces an out-of-line
   --  call and loses the immediate operand of PALIGNR. Keep the bindings
   --  bare. Only the single-instruction wrappers are trusted.
   type Native_Bytes is array (Bytes'Range) of Integer_8
   with Alignment => 16, Convention => C;
   pragma Machine_Attribute (Native_Bytes, "vector_type");
   type Native_Words is array (Words'Range) of Integer_16
   with Alignment => 16, Convention => C;
   pragma Machine_Attribute (Native_Words, "vector_type");
   --  GCC requires signed lanes. GNATprove checks the conversions and
   --  proves that both unsigned views survive the trip to the native type.
   function To_Native is new Ada.Unchecked_Conversion (Bytes, Native_Bytes);
   function To_Native is new Ada.Unchecked_Conversion (Words, Native_Words);
   function View is new Ada.Unchecked_Conversion (Native_Bytes, Bytes);
   function View is new Ada.Unchecked_Conversion (Native_Words, Words);
   function Native (X : Bytes) return Native_Bytes
   is (To_Native (X))
   with Inline_Always, Post => View (Native'Result) = X;
   function Native (X : Words) return Native_Words
   is (To_Native (X))
   with Inline_Always, Post => View (Native'Result) = X;

   package HW is
      function Shuffle (X, Y : Native_Bytes) return Native_Bytes
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_pshufb128";
      function Mask (X : Native_Bytes) return Integer
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_pmovmskb128";
      function Greater (X, Y : Native_Bytes) return Native_Bytes
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_pcmpgtb128";
      function Saturating_Sub (X, Y : Native_Bytes) return Native_Bytes
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_psubusb128";
      function Equal (X, Y : Native_Words) return Native_Words
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_pcmpeqw128";
      function Zip_Low (X, Y : Native_Words) return Native_Words
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_punpcklwd128";
      function Zip_High (X, Y : Native_Words) return Native_Words
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_punpckhwd128";
      function Above (X, Y : Native_Words) return Native_Words
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_pcmpgtw128";
      function Pack (X, Y : Native_Words) return Native_Bytes
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_packsswb128";
      function Bit_And (X, Y : Longs) return Longs
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_pand128";
      function Bit_Or (X, Y : Longs) return Longs
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_por128";
      function Bit_Xor (X, Y : Longs) return Longs
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_pxor128";
      function Test_Zero (X, Y : Longs) return Integer
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_ptestz128";
      function Align (X, Y : Longs; N : Integer) return Longs
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_palignr128";
      function Left (X : Native_Words; N : Integer) return Native_Words
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_psllwi128";
      function Right (X : Native_Words; N : Integer) return Native_Words
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_ia32_psrlwi128";
   end HW;

   function Shuffle (X, Y : Bytes) return Bytes
   is (View (HW.Shuffle (Native (X), Native (Y))))
   with SPARK_Mode => Off;
   --  Bit I of the mask is the most significant bit of byte I.
   function Mask (X : Bytes) return Integer
   is (HW.Mask (Native (X)))
   with SPARK_Mode => Off;
   function Greater (X, Y : Bytes) return Bytes
   is (View (HW.Greater (Native (X), Native (Y))))
   with SPARK_Mode => Off;
   function Saturating_Sub (X, Y : Bytes) return Bytes
   is (View (HW.Saturating_Sub (Native (X), Native (Y))))
   with SPARK_Mode => Off;
   function Equal (X, Y : Words) return Words
   is (View (HW.Equal (Native (X), Native (Y))))
   with SPARK_Mode => Off;
   function Zip_Low (X, Y : Words) return Words
   is (View (HW.Zip_Low (Native (X), Native (Y))))
   with SPARK_Mode => Off;
   function Zip_High (X, Y : Words) return Words
   is (View (HW.Zip_High (Native (X), Native (Y))))
   with SPARK_Mode => Off;
   function Above (X, Y : Words) return Words
   is (View (HW.Above (Native (X), Native (Y))))
   with SPARK_Mode => Off;
   function Pack (X, Y : Words) return Bytes
   is (View (HW.Pack (Native (X), Native (Y))))
   with SPARK_Mode => Off;
   function Bit_And (X, Y : Longs) return Longs
   is (HW.Bit_And (X, Y))
   with SPARK_Mode => Off;
   function Bit_Or (X, Y : Longs) return Longs
   is (HW.Bit_Or (X, Y))
   with SPARK_Mode => Off;
   function Bit_Xor (X, Y : Longs) return Longs
   is (HW.Bit_Xor (X, Y))
   with SPARK_Mode => Off;
   function Test_Zero (X, Y : Longs) return Integer
   is (HW.Test_Zero (X, Y))
   with SPARK_Mode => Off;
   function Align (X, Y : Longs; N : Integer) return Longs
   is (case N is
         when 104    => HW.Align (X, Y, 104),
         when 112    => HW.Align (X, Y, 112),
         when others => HW.Align (X, Y, 120))
   with SPARK_Mode => Off;
   function Left (X : Words; N : Integer) return Words
   is (View (HW.Left (Native (X), N)))
   with SPARK_Mode => Off;
   function Right (X : Words; N : Integer) return Words
   is (View (HW.Right (Native (X), N)))
   with SPARK_Mode => Off;
end SPARK_SIMD.SSE;
