with Interfaces;             use Interfaces;
with Test_Checks;            use Test_Checks;
with FS_Codecs.Vectors;      use FS_Codecs.Vectors;
with FS_Codecs.Vectors.AVX2; use FS_Codecs.Vectors.AVX2;

--  Compare the instruction bindings with two independent 128-bit halves.
--  Different byte values on each side expose swapped or repeated halves.

procedure AVX2_Checks is
   X, Y : Pair;
begin
   for K in Unsigned_8 loop
      for H in Half loop
         for I in Lane loop
            X (H) (I) := K + Unsigned_8 (16 * H + I);
            Y (H) (I) := K xor Unsigned_8 (73 * H + 7 * I);
         end loop;
      end loop;
      Check (Value (Hold (X)) = X, "AVX2 register round trip");
      Check (Bridge (Y, X) = (Y (1), X (0)), "AVX2 bridge");
      for N in Lookback loop
         Check
           (Previous (X, Bridge (Y, X), N)
            = (Previous (X (0), Y (1), N), Previous (X (1), X (0), N)),
            "AVX2 lookback");
      end loop;
      for H in Half loop
         Check (Shuffle (X, Y) (H) = Shuffle (X (H), Y (H)), "AVX2 shuffle");
         Check
           (Saturating_Sub (X, Y) (H) = Saturating_Sub (X (H), Y (H)),
            "AVX2 subtraction");
         Check (Right_Four (X) (H) = B (Right (W (X (H)), 4)), "AVX2 shift");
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
