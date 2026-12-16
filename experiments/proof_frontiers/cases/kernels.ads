with Interfaces; use Interfaces;

package Kernels
  with Pure, SPARK_Mode, Always_Terminates
is

   -- Levenshtein distance, including insertions, deletions and substitutions.
   subtype Size is Natural range 0 .. 4096;
   function Cost (A, B : String; I, J : Size) return Natural
   is (if I = 0
       then J
       elsif J = 0
       then I
       else
         Natural'Min
           (1 + Natural'Min (Cost (A, B, I - 1, J), Cost (A, B, I, J - 1)),
            Boolean'Pos (A (I) /= B (J)) + Cost (A, B, I - 1, J - 1)))
   with
     Ghost,
     Pre                =>
       A'First = 1 and B'First = 1 and I <= A'Length and J <= B'Length,
     Post               => Cost'Result <= I + J,
     Subprogram_Variant => (Decreases => I + J);

   function Distance (A, B : String) return Natural
   with
     Pre  =>
       A'First = 1 and B'First = 1 and A'Length in Size and B'Length in Size,
     Post => Distance'Result = Cost (A, B, A'Length, B'Length);

   -- Common prefix of two ordinary suffixes in the same text.
   function Common (S : String; A, B : Positive; N : Natural) return Boolean
   is ((for all K in 0 .. N - 1 => S (A + K) = S (B + K))
       and then (N = S'Last - Positive'Max (A, B) + 1
                 or else S (A + N) /= S (B + N)))
   with
     Ghost,
     Pre =>
       A in S'Range
       and then B in S'Range
       and then N <= S'Last - Positive'Max (A, B) + 1;

   function LCP (S : String; A, B : Positive) return Natural
   with
     Pre  => A in S'Range and B in S'Range,
     Post =>
       LCP'Result <= S'Last - Positive'Max (A, B) + 1
       and then Common (S, A, B, LCP'Result);

   -- Word_Length from decimal formatting, including the 20-digit case.
   function Length (V : Unsigned_64; Limit : Positive) return Positive
   is (if V < 10 or else Limit = 1 then 1 else 1 + Length (V / 10, Limit - 1))
   with
     Ghost,
     Post               => Length'Result <= Limit,
     Subprogram_Variant => (Decreases => Limit);

   function Places (V : Unsigned_64) return Positive
   with Post => Places'Result = Length (V, 20);
end Kernels;
