with FS_Codecs.UTF8_Groups;
with AVX2_Checks;
with FS_Codecs.SIMD_CPU;
with Interfaces;        use Interfaces;
with Test_Checks;       use Test_Checks;
with FS_Codecs.Vectors; use FS_Codecs.Vectors;

procedure Vector_Checks is
   X, Y  : Bytes;
   A, B1 : Words;
begin
   if FS_Codecs.SIMD_CPU.Has_AVX2 then
      AVX2_Checks;
   end if;
   --  Exercise every movemask, including both ends of the register.
   for M in 0 .. 65535 loop
      for I in Lane loop
         X (I) := (if M / 2**I mod 2 = 1 then 16#80# else 0);
      end loop;
      Check (Mask (X) = M, "movemask");
      Check (All_Zero (X) = (M = 0), "zero test");
   end loop;

   --  Move a single continuation through all four 16-byte chunks.
   --  Consuming the last byte must shift in NUL padding, so all 15
   --  visible end bits are set once the window is empty.
   declare
      S    : String (1 .. 64) := (others => 'a');
      Bits : Unsigned_64;
   begin
      for J in S'Range loop
         S (J) := Character'Val (16#BF#);
         Bits := FS_Codecs.UTF8_Groups.Window_Mask (S, 0);
         Check (Bits = Shift_Left (1, J - 1), "window continuation");
         for N in 1 .. 4 loop
            Bits := FS_Codecs.UTF8_Groups.Drop (Bits, 16);
            Check
              (FS_Codecs.UTF8_Groups.End_Mask (Bits)
               = (if J - 16 * N in 2 .. 16
                  then 16#7FFF# - Shift_Left (1, J - 16 * N - 2)
                  else 16#7FFF#),
               "shifted group mask");
         end loop;
         S (J) := 'a';
      end loop;
   end;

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
         begin
            Check
              ((for all I in Lane =>
                  Integer (R (I))
                  = Integer'Max (0, Integer (X (I)) - Integer (Y (I)))),
               "unsigned saturating subtraction");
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
   Check
     (W (X) (0) = 16#0201# and then W (X) (7) = 16#100F#,
      "little-endian words");
end Vector_Checks;
