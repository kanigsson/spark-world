--  GNAT x86 intrinsics. The only semantic fact needed for the bounds
--  proof is the 16-bit range of the movemask. Loads convert a value
--  through an aligned type so even an unaligned source slice is legal.
with Ada.Unchecked_Conversion;
with Interfaces; use Interfaces;

package Vectors
  with SPARK_Mode, Always_Terminates
is
   type Bytes is array (0 .. 15) of Integer_8
   with Alignment => 16, Convention => C;
   pragma Machine_Attribute (Bytes, "vector_type");
   type Words is array (0 .. 7) of Integer_16
   with Alignment => 16, Convention => C;
   pragma Machine_Attribute (Words, "vector_type");
   type Longs is array (0 .. 1) of Integer_64
   with Alignment => 16, Convention => C;
   pragma Machine_Attribute (Longs, "vector_type");

   subtype Octets is String (1 .. 16);
   subtype Units is Wide_String (1 .. 8);
   type Aligned_String is new String (1 .. 16) with Alignment => 16;
   type Aligned_Wide is new Wide_String (1 .. 8) with Alignment => 16;
   function As_Bytes is new Ada.Unchecked_Conversion (Aligned_String, Bytes);
   function As_Bytes is new Ada.Unchecked_Conversion (Aligned_Wide, Bytes);
   function Load (X : Octets) return Bytes
   is (As_Bytes (Aligned_String (X)))
   with Inline_Always;
   function Load (X : Units) return Bytes
   is (As_Bytes (Aligned_Wide (X)))
   with Inline_Always;
   function Store is new Ada.Unchecked_Conversion (Bytes, Octets);
   function Store is new Ada.Unchecked_Conversion (Bytes, Units);
   function W is new Ada.Unchecked_Conversion (Bytes, Words);
   function B is new Ada.Unchecked_Conversion (Words, Bytes);
   function L is new Ada.Unchecked_Conversion (Bytes, Longs);
   function B is new Ada.Unchecked_Conversion (Longs, Bytes);

   Zero : constant Bytes := (others => 0);
   function Shuffle (X, Y : Bytes) return Bytes
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_pshufb128",
     Global        => null;
   function Mask (X : Bytes) return Integer
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_pmovmskb128",
     Global        => null,
     Post          => Mask'Result in 0 .. 65535;
   function Greater (X, Y : Bytes) return Bytes
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_pcmpgtb128",
     Global        => null;
   function Equal (X, Y : Words) return Words
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_pcmpeqw128",
     Global        => null;
   function Zip_Low (X, Y : Words) return Words
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_punpcklwd128",
     Global        => null;
   function Zip_High (X, Y : Words) return Words
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_punpckhwd128",
     Global        => null;
   function Above (X, Y : Words) return Words
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_pcmpgtw128",
     Global        => null;
   function Pack (X, Y : Words) return Bytes
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_packsswb128",
     Global        => null;
   function Bit_And (X, Y : Longs) return Longs
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_pand128",
     Global        => null;
   function Bit_Or (X, Y : Longs) return Longs
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_por128",
     Global        => null;
   function Bit_Xor (X, Y : Longs) return Longs
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_pxor128",
     Global        => null;
   function Test_Zero (X, Y : Longs) return Integer
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_ptestz128",
     Global        => null;
   function Align (X, Y : Longs; N : Integer) return Longs
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_palignr128",
     Global        => null;
   function Left (X : Words; N : Integer) return Words
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_psllwi128",
     Global        => null;
   function Right (X : Words; N : Integer) return Words
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_ia32_psrlwi128",
     Global        => null;

   function "and" (X, Y : Bytes) return Bytes
   is (B (Bit_And (L (X), L (Y))))
   with Inline_Always;
   function "or" (X, Y : Bytes) return Bytes
   is (B (Bit_Or (L (X), L (Y))))
   with Inline_Always;
   function "xor" (X, Y : Bytes) return Bytes
   is (B (Bit_Xor (L (X), L (Y))))
   with Inline_Always;
   function All_Zero (X : Bytes) return Boolean
   is (Test_Zero (L (X), L (X)) /= 0)
   with Inline_Always;
end Vectors;
