with Interfaces;           use Interfaces;
with FS_Codecs.Layouts;    use FS_Codecs.Layouts;
with FS_Codecs.Vectors;    use FS_Codecs.Vectors;
with FS_Codecs.UTF8_Model; use FS_Codecs.UTF8_Model;

package FS_Codecs.UTF8_Groups
  with SPARK_Mode, Always_Terminates
is
   --  Bit j is set when the next byte is not a continuation.
   function Bit (M : Unsigned_16; J : Natural) return Boolean
   is ((M and Shift_Left (1, J)) /= 0)
   with Ghost;

   function Marked (X : Bytes; M : Unsigned_16) return Boolean
   is (for all J in 0 .. 14 => Bit (M, J) = (not Trail (X (J + 1))))
   with Ghost;

   --  One bit per byte of a validated window. A group reads the low
   --  16 bits, then drops exactly the number of bytes it consumed.
   function Continuation (Bits : Unsigned_64; J : Natural) return Boolean
   is ((Shift_Right (Bits, J) and 1) /= 0)
   with Ghost;

   function Covers
     (S : String; I, N : Natural; Bits : Unsigned_64) return Boolean
   is (for all J in 0 .. N - 1 =>
         Continuation (Bits, J) = Trail (Raw (S, Position (I) + Position (J))))
   with Ghost, Pre => N <= 64;

   function Window_Mask (S : String; I : Natural) return Unsigned_64
   with
     Inline_Always,
     Pre  => S'Length - I >= 64,
     Post => Covers (S, I, 64, Window_Mask'Result);

   function Drop (Bits : Unsigned_64; Count : Positive) return Unsigned_64
   with
     Inline_Always,
     Pre  => Count <= 16,
     Post =>
       (for all J in 0 .. 63 =>
          Continuation (Drop'Result, J) = Continuation (Bits, J + Count));

   procedure Lemma_Drop
     (S : String; I, N : Natural; Bits : Unsigned_64; Count : Positive)
   with
     Ghost,
     Pre  =>
       N in 16 .. 64
       and then S'Length - I >= N
       and then Count <= 16
       and then Covers (S, I, N, Bits),
     Post => Covers (S, I + Count, N - Count, Drop (Bits, Count));

   function End_Mask (X : Bytes) return Unsigned_16
   with
     Inline_Always,
     Post => End_Mask'Result < 32768 and Marked (X, End_Mask'Result);

   function End_Mask (Bits : Unsigned_64) return Unsigned_16
   with
     Inline_Always,
     Post =>
       End_Mask'Result < 32768
       and (for all J in 0 .. 14 =>
              Bit (End_Mask'Result, J) = (not Continuation (Bits, J + 1)));

   --  A run of continuations followed by a non-continuation. At the
   --  right edge only the eight-pair fast path can reach byte 16.
   function Segment (X : Bytes; A, B : Natural) return Boolean
   is (B <= 16
       and then B - A in 1 .. 4
       and then (if B - A >= 2 then Trail (X (A + 1)))
       and then (if B - A >= 3 then Trail (X (A + 2)))
       and then (if B - A = 4 then Trail (X (A + 3)))
       and then (if B - A < 4
                 then
                   (if B < 16
                    then not Trail (X (B))
                    else B - A = 2 and X (A) <= 16#DF#)))
   with Ghost;

   function Partitioned (X : Bytes; P : Stops; N : Group_Size) return Boolean
   is (P (0) = 0 and (for all J in 1 .. N => Segment (X, P (J - 1), P (J))))
   with Ghost;

   procedure Split (X : Bytes; M : Unsigned_16; S : Step; P : Stops)
   with
     Ghost,
     Pre  =>
       M < 32768
       and then Marked (X, M)
       and then Fits (Natural (M and 4095), S, P),
     Post => Partitioned (X, P, Count (S.Id));

   Singles : constant Stops := (0, 1, 2, 3, 4, 5, 6, 7, 8);
   Pairs   : constant Stops := (0, 2, 4, 6, 8, 10, 12, 14, 16);
   Triples : constant Stops := (0, 3, 6, 9, 12, 15, others => 0);
   procedure Uniform (X : Bytes; M : Unsigned_16)
   with
     Ghost,
     Pre  => M < 32768 and Marked (X, M),
     Post =>
       (if (M and 255) = 255 then Partitioned (X, Singles, 8))
       and (if M = 16#2AAA# and X (14) <= 16#DF#
            then Partitioned (X, Pairs, 8))
       and (if M = 16#4924# then Partitioned (X, Triples, 5));

   --  Gathered characters are in reverse byte order with zero fill.
   --  Bit 6 of the final continuation is zero, so retaining seven bits
   --  there also handles ASCII without a special case.
   function Pair (A, B : Octet) return Unsigned_16
   is (Unsigned_16 (A and 127) or Shift_Left (Unsigned_16 (B and 63), 6))
   with Ghost;
   function Combine (X : Bytes) return Bytes
   with
     Inline_Always,
     Post =>
       (for all J in Words'Range =>
          Word_At (Combine'Result, J) = Pair (X (2 * J), X (2 * J + 1)));

   function Rev (X : Bytes; A, B, J : Natural) return Octet
   is (if J < B - A then X (B - 1 - J) else 0)
   with Ghost, Pre => B <= 16;
   function Part (X : Bytes; A, B, J : Natural) return Natural
   is (Natural (Pair (Rev (X, A, B, J), Rev (X, A, B, J + 1))))
   with Ghost, Pre => B <= 16 and J <= 2;
   function BMP (X : Bytes; A, B : Natural) return Natural
   is ((Part (X, A, B, 2) mod 16) * 4096 + Part (X, A, B, 0))
   with Ghost, Pre => B <= 16;
   --  Describe the emitted words even before using input validity.
   --  Widen copies all eight bits for singletons. The other paths
   --  discard the top bit. These agree on valid ASCII.
   function Produced
     (X : Bytes; T : Units; A, B, C, D : Natural) return Boolean
   is (B <= 16
       and then C <= 8
       and then D <= 8
       and then (if Rev (X, A, B, 3) = 0
                 then
                   D = C + 1
                   and then (Wide_Character'Pos (T (C + 1)) = BMP (X, A, B)
                             or else (B - A = 1
                                      and then Wide_Character'Pos (T (C + 1))
                                               = Natural (X (A))))
                 else
                   D = C + 2
                   and then Wide_Character'Pos (T (C + 1))
                            = 16#D7C0#
                              + (Part (X, A, B, 2) mod 512) * 4
                              + Part (X, A, B, 0) / 1024
                   and then Wide_Character'Pos (T (C + 2))
                            = 16#DC00# + Part (X, A, B, 0) mod 1024))
   with Ghost;
   function Output
     (X : Bytes; T : Units; P, Q : Stops; N : Group_Size) return Boolean
   is (Q (0) = 0
       and (for all J in 1 .. N =>
              Produced (X, T, P (J - 1), P (J), Q (J - 1), Q (J))))
   with Ghost;
end FS_Codecs.UTF8_Groups;
