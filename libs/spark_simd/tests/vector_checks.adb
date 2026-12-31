with Interfaces;     use Interfaces;
with Test_Checks;    use Test_Checks;
with SPARK_SIMD.SSE; use SPARK_SIMD.SSE;

procedure Vector_Checks is
   X, Y  : Bytes;
   A, B1 : Words;

   function Signed (V : Unsigned_8) return Integer
   is (if V < 128 then Integer (V) else Integer (V) - 256);
begin
   --  Exercise every movemask, including both ends of the register.
   for M in 0 .. 65535 loop
      for I in Lane loop
         X (I) := (if M / 2**I mod 2 = 1 then 16#80# else 0);
      end loop;
      Check (Mask (X) = M, "movemask");
      Check (All_Zero (X) = (M = 0), "zero test");
   end loop;

   --  Each lane sees all 65,536 operand pairs. Vary the lanes to
   --  expose any accidental permutation or broadcast.
   for U in Unsigned_8 loop
      for V in Unsigned_8 loop
         for I in Lane loop
            X (I) := U + Unsigned_8 (I);
            Y (I) := V - Unsigned_8 (I);
         end loop;
         declare
            R : constant Bytes := Saturating_Sub (X, Y);
            G : constant Bytes := Greater (X, Y);
         begin
            Check
              ((for all I in Lane =>
                  Integer (R (I))
                  = Integer'Max (0, Integer (X (I)) - Integer (Y (I)))),
               "unsigned saturating subtraction");
            Check
              ((for all I in Lane =>
                  G (I)
                  = (if Signed (X (I)) > Signed (Y (I)) then 255 else 0)),
               "signed byte comparison");
         end;
      end loop;
   end loop;

   for I in Lane loop
      X (I) := Unsigned_8 (I + 1);
      Y (I) := Unsigned_8 (I + 17);
   end loop;
   for Count in Lookback loop
      declare
         R : constant Bytes := Previous (Y, X, Count);
      begin
         Check
           ((for all I in Lane => R (I) = Unsigned_8 (17 + I - Count)),
            "cross-register lookback");
      end;
   end loop;
   --  Pass a nonstatic aggregate directly to the inlined instruction.
   for Selector in Unsigned_8 loop
      declare
         R        : constant Bytes := Shuffle (X, (others => Selector));
         Expected : constant Unsigned_8 :=
           (if Selector < 128 then Selector mod 16 + 1 else 0);
      begin
         Check (R = (R'Range => Expected), "shuffle control" & Selector'Image);
      end;
   end loop;

   for V in Unsigned_8 loop
      for I in Lane loop
         X (I) := V + Unsigned_8 (I);
         Y (I) := V xor Unsigned_8 (13 * I);
      end loop;
      Check
        ((for all I in Lane =>
            High_Nibbles (X) (I) = X (I) / 16
            and "and" (X, Y) (I) = (X (I) and Y (I))
            and "or" (X, Y) (I) = (X (I) or Y (I))
            and "xor" (X, Y) (I) = (X (I) xor Y (I))),
         "byte operations");
   end loop;

   --  Signed saturation at both cutoffs, with different source halves.
   A := (16#8000#, 16#FF7F#, 16#FF80#, 16#FF81#, 127, 128, 129, 32767);
   B1 := (0, 1, 2, 3, 4, 5, 6, 16#FFFF#);
   Check
     (Pack (A, B1)
      = (128, 128, 128, 129, 127, 127, 127, 127, 0, 1, 2, 3, 4, 5, 6, 255),
      "signed pack");
   Check
     (Above (A, B1) = (0, 0, 0, 0, 65535, 65535, 65535, 65535),
      "signed words");
   Check
     (Equal (A, B1) = Words'(others => 0)
      and Equal (A, A) = Words'(others => 65535),
      "word equality");
   Check
     (Zip_Low (A, B1) = (A (0), 0, A (1), 1, A (2), 2, A (3), 3)
      and Zip_High (A, B1) = (127, 4, 128, 5, 129, 6, 32767, 65535),
      "interleave words");
   Check
     (Blend_Bytes (A, B1)
      = (0, 0, 127, 0, 128, 0, 129, 0, 127, 0, 128, 0, 129, 0, 255, 255),
      "alternating low and high bytes");
   for N in 0 .. 15 loop
      declare
         L : constant Words := Left (A, N);
         R : constant Words := Right (A, N);
      begin
         Check
           ((for all I in A'Range =>
               L (I) = Shift_Left (A (I), N)
               and R (I) = Shift_Right (A (I), N)),
            "logical shifts");
      end;
   end loop;
   Check
     (W (B (A)) = A and then Load (Units'(Store (B (A)))) = B (A),
      "wide round trip");
   Check (Load (Octets'(Store (X))) = X, "narrow round trip");
   X := Load (Octets'("abcdefghijklmnop"));
   Check
     (W (X) (0) = 16#6261# and then W (X) (7) = 16#706F#,
      "little-endian words");
end Vector_Checks;
