with Interfaces; use Interfaces;

package body UTF8_Lookup
  with SPARK_Mode
is
   --  Keiser-Lemire lookup validation. A set bit in the intersection of
   --  three tables identifies an illegal pair, except bit 7 which identifies
   --  adjacent continuations. Those are required exactly when a lead two
   --  or three positions back needs another continuation.
   --
   --  Byte constants encode the lookup4 flags from simdutf
   --  (see LICENSE-simdutf). From least to most significant they mark
   --  a missing continuation, an excess continuation, overlong E0,
   --  out-of-range F4..FF, surrogate ED, overlong C0/C1, illegal
   --  F0/F5..FF followed by 80..8F, and adjacent continuations.
   High_Lead : constant Bytes :=
     (0 .. 7 => 2, 8 .. 11 => 16#80#, 12 => 33, 13 => 1, 14 => 21, 15 => 73);
   Low_Lead  : constant Bytes :=
     (0      => 16#E7#,
      1      => 16#A3#,
      2 .. 3 => 16#83#,
      4      => 16#8B#,
      13     => 16#DB#,
      others => 16#CB#);
   High_Next : constant Bytes :=
     (8 => 16#E6#, 9 => 16#AE#, 10 .. 11 => 16#BA#, others => 1);
   Nibble    : constant Bytes := (others => 15);

   function Hi (V : Octet) return Octet
   is (Shift_Right (V, 4))
   with Ghost;
   function Lo (V : Octet) return Octet
   is (V and 15)
   with Ghost;

   function Lookup (C, D : Octet) return Octet
   is (High_Lead (Integer (Hi (C)))
       and Low_Lead (Integer (Lo (C)))
       and High_Next (Integer (Hi (D))))
   with Ghost;

   function Due (A, B : Octet) return Octet
   is (if A >= 16#F0# or B >= 16#E0# then 128 else 0)
   with Ghost;

   --  Prove the three table entries and the required continuation bit
   --  agree with the scalar rule for any four bytes, even after errors.
   procedure Lemma_Lookup (A, B, C, D : Octet)
   with
     Ghost,
     Global => null,
     Post   =>
       (Lookup (C, D) = Due (A, B))
       = Legal (Canon (A), Canon (B), Canon (C), Canon (D))
   is
   begin
      null;
   end Lemma_Lookup;

   --  Word shifts mix adjacent bytes. Masking off the upper nibble
   --  gives the independent byte shifts needed for the table indices.
   function Upper (X : Bytes) return Bytes
   with
     Inline_Always,
     Post => (for all I in Lane => Upper'Result (I) = Hi (X (I)))
   is
      R : constant Bytes := B (Right (W (X), 4)) and Nibble;
   begin
      for I in Lane loop
         pragma Assert (R (I) = Hi (X (I)));
      end loop;
      return R;
   end Upper;

   function Flags (C, D : Bytes) return Bytes
   with
     Inline_Always,
     Post => (for all I in Lane => Flags'Result (I) = Lookup (C (I), D (I)))
   is
   begin
      return
        (Shuffle (High_Lead, Upper (C))
         and Shuffle (Low_Lead, C and Nibble)
         and Shuffle (High_Next, Upper (D)));
   end Flags;

   --  The high bit survives unsigned saturating subtraction exactly
   --  for B >= E0 or A >= F0. Saturation prevents underflow setting it.
   function Required (A, B : Bytes) return Bytes
   with
     Inline_Always,
     Post => (for all I in Lane => Required'Result (I) = Due (A (I), B (I)))
   is
   begin
      return
        ((Saturating_Sub (B, (others => 16#60#))
          or Saturating_Sub (A, (others => 16#70#)))
         and Bytes'(others => 128));
   end Required;

   function Errors (Prev, X : Bytes) return Bytes is
      P1 : constant Bytes := Previous (X, Prev, 1);
      P2 : constant Bytes := Previous (X, Prev, 2);
      P3 : constant Bytes := Previous (X, Prev, 3);
      R  : constant Bytes := Flags (P1, X) xor Required (P3, P2);
   begin
      for I in Lane loop
         pragma
           Loop_Invariant
             (for all J in Lane =>
                (if J < I then (R (J) = 0) = Valid_Lane (Prev, X, J)));
         Lemma_Lookup (P3 (I), P2 (I), P1 (I), X (I));
         pragma
           Assert
             ((R (I) = 0) = (Lookup (P1 (I), X (I)) = Due (P3 (I), P2 (I))));
         pragma Assert ((R (I) = 0) = Valid_Lane (Prev, X, I));
      end loop;
      return R;
   end Errors;
end UTF8_Lookup;
