with Interfaces;           use Interfaces;
with FS_Codecs.Vectors;    use FS_Codecs.Vectors;
with FS_Codecs.UTF8_Model; use FS_Codecs.UTF8_Model;

package FS_Codecs.UTF8_Lookup
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Window_Index is Integer range -3 .. 15;
   function Item (Prev, X : Bytes; I : Window_Index) return Octet
   is (Canon (if I < 0 then Prev (16 + I) else X (I)))
   with Ghost;

   function Valid_Lane (Prev, X : Bytes; I : Lane) return Boolean
   is (Legal
         (Item (Prev, X, I - 3),
          Item (Prev, X, I - 2),
          Item (Prev, X, I - 1),
          Item (Prev, X, I)))
   with Ghost;

   function Valid_Lanes (Prev, X : Bytes) return Boolean
   is (for all I in Lane => Valid_Lane (Prev, X, I))
   with Ghost;

   function Errors (Prev, X : Bytes) return Bytes
   with
     Inline_Always,
     Global => null,
     Post   => (Errors'Result = Zero) = Valid_Lanes (Prev, X);

private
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
       = Legal (Canon (A), Canon (B), Canon (C), Canon (D));
   --  Both widths reduce to this check once the three lookbacks have
   --  been aligned with the bytes in a 128-bit half.
   procedure Check_Half (Prev, X, P1, P2, P3, R : Bytes)
   with
     Ghost,
     Pre  =>
       (for all I in Lane =>
          P1 (I) = (if I < 1 then Prev (15 + I) else X (I - 1))
          and P2 (I) = (if I < 2 then Prev (14 + I) else X (I - 2))
          and P3 (I) = (if I < 3 then Prev (13 + I) else X (I - 3))
          and R (I) = (Lookup (P1 (I), X (I)) xor Due (P3 (I), P2 (I)))),
     Post => (R = Zero) = Valid_Lanes (Prev, X);
end FS_Codecs.UTF8_Lookup;
