with Interfaces;      use Interfaces;
with Test_Checks;     use Test_Checks;
with SPARK_SIMD.SSE;  use SPARK_SIMD.SSE;
with SPARK_SIMD.AVX2; use SPARK_SIMD.AVX2;

--  Compare the instruction bindings with two independent 128-bit halves.
--  Different byte values on each side expose swapped or repeated halves.

procedure AVX2_Checks is
   X, Y : Pair;
begin
   --  All alignments, including a slice ending at the largest index.
   declare
      S : String (Positive'Last - 62 .. Positive'Last);
   begin
      for J in S'Range loop
         S (J) := Character'Val (J - S'First);
      end loop;
      for J in S'First .. S'Last - 31 loop
         X := Load (S (J .. J + 31));
         Check
           (X (0) = Load (S (J .. J + 15))
            and X (1) = Load (S (J + 16 .. J + 31))
            and Store (X) = S (J .. J + 31),
            "unaligned load and store");
      end loop;
   end;
   for K in Unsigned_8 loop
      for H in Half loop
         for I in Lane loop
            X (H) (I) := K + Unsigned_8 (16 * H + I);
            Y (H) (I) := K xor Unsigned_8 (73 * H + 7 * I);
         end loop;
      end loop;
      Check (Value (Hold (X)) = X, "AVX2 register round trip");
      Check (Load (Store (X)) = X, "AVX2 byte round trip");
      Check (Fold_Or (X) = (X (0) or X (1)), "AVX2 mask reduction");
      Check (Bridge (Y, X) = (Y (1), X (0)), "AVX2 bridge");
      for N in Lookback loop
         Check
           (Previous (X, Bridge (Y, X), N)
            = (Previous (X (0), Y (1), N), Previous (X (1), X (0), N)),
            "AVX2 lookback");
      end loop;
      for H in Half loop
         Check
           (High_Nibbles (X) (H) = High_Nibbles (X (H)), "AVX2 high nibbles");
         Check (Shuffle (X, Y) (H) = Shuffle (X (H), Y (H)), "AVX2 shuffle");
         Check
           (Saturating_Sub (X, Y) (H) = Saturating_Sub (X (H), Y (H)),
            "AVX2 subtraction");
         for N in 0 .. 15 loop
            Check (Right (X, N) (H) = B (Right (W (X (H)), N)), "AVX2 shift");
         end loop;
         Check ("and" (X, Y) (H) = (X (H) and Y (H)), "AVX2 AND");
         Check ("or" (X, Y) (H) = (X (H) or Y (H)), "AVX2 OR");
         Check ("xor" (X, Y) (H) = (X (H) xor Y (H)), "AVX2 XOR");
      end loop;
   end loop;
   X := Empty;
   Check (Test_Zero (X, X) = 1, "AVX2 zero");
   for H in Half loop
      for I in Lane loop
         X (H) (I) := 128;
         Check
           (Test_Zero (X, X) = 0
            and Test_Zero (X, (others => (others => 127))) = 1,
            "AVX2 bit test");
         X (H) (I) := 0;
      end loop;
   end loop;
end AVX2_Checks;
