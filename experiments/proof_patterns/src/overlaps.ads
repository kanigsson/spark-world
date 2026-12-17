package Overlaps
  with SPARK_Mode, Pure, Always_Terminates
is
   procedure Paint (S : in out String; A, B, C, D : Positive; X, Y : Character)
   with
     Pre  => A in S'Range and B in S'Range and C in S'Range and D in S'Range,
     Post =>
       (for all K in S'Range =>
          S (K)
          = (if K in C .. D then Y elsif K in A .. B then X else S'Old (K)));

   -- Shift twice inside the same range, retaining the leftmost character.
   procedure Shift_Twice (S : in out String; A, B : Positive)
   with
     Pre  => A in S'Range and B in S'Range and A < B,
     Post =>
       (for all K in S'Range =>
          S (K)
          = (if K in A + 1 .. B
             then S'Old (Integer'Max (A, K - 2))
             else S'Old (K)));
end Overlaps;
