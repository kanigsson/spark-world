private package BWT_Induced.Suffixes.Kasai
  with SPARK_Mode, Ghost
is
   procedure Symmetric
     (S : String; Stops : Boundaries; A, B : Positive; H : Natural)
   with
     Pre                =>
       Supported (S, Stops)
       and then A in S'Range
       and then B in S'Range
       and then Common (S, Stops, A, B, H),
     Post               => Common (S, Stops, B, A, H),
     Subprogram_Variant => (Decreases => H);

   --  Removing an equal first byte from both suffixes preserves the
   --  mismatch or document end that stopped their common prefix.
   procedure Next_Exact
     (S : String; Stops : Boundaries; A, B, Length : Positive)
   with
     Pre  =>
       Supported (S, Stops)
       and then A in S'Range
       and then A < S'Last
       and then B in S'Range
       and then B < S'Last
       and then Length <= S'Length
       and then Common (S, Stops, A, B, Length)
       and then not Common (S, Stops, A, B, Length + 1),
     Post =>
       Common (S, Stops, A + 1, B + 1, Length - 1)
       and then not Common (S, Stops, A + 1, B + 1, Length);

   --  A and B are predecessor and successor in finite suffix order. When
   --  their first H+1 bytes match, the predecessor of B+1 matches H bytes.
   procedure Carry
     (S        : String;
      Stops    : Boundaries;
      SA, Rank : Positions;
      A, B     : Positive;
      H        : Positive)
   with
     Pre  =>
       Is_Suffix_Array (S, Stops, SA)
       and then Rank'First = 1
       and then Rank'Length = S'Length
       and then (for all P in S'Range =>
                   Rank (P) in SA'Range and then SA (Rank (P)) = P)
       and then A in S'Range
       and then B in S'Range
       and then Rank (A) < Rank (B)
       and then H < S'Length
       and then Common (S, Stops, A, B, H + 1),
     Post =>
       Rank (B + 1) > 1
       and then Common (S, Stops, B + 1, SA (Rank (B + 1) - 1), H);
end BWT_Induced.Suffixes.Kasai;
