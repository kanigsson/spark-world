package body Grid_Bridge
  with SPARK_Mode
is
   function Encode_Row (X : Symbol; B : Sequence) return Row
   with
     Ghost => Static,
     Post  =>
       (for all J in 1 .. B'Length =>
          In_Row (Encode_Row'Result, To_Big_Integer (J))
          = (X = B (B'First + (J - 1))))
   is
      R : Row := (Matches => Bits.Empty_Sequence);
   begin
      for J in 1 .. B'Length loop
         R.Matches := Bits.Add (R.Matches, X = B (B'First + (J - 1)));
         pragma Loop_Invariant (Bits.Length (R.Matches) = To_Big_Integer (J));
         pragma
           Loop_Invariant
             (for all K in 1 .. J =>
                In_Row (R, To_Big_Integer (K)) = (X = B (B'First + (K - 1))));
      end loop;
      return R;
   end Encode_Row;

   function Encode (A, B : Sequence) return Grid is
      G : Grid := (Rows.Empty_Sequence, To_Big_Integer (B'Length));
   begin
      for I in 1 .. A'Length loop
         G.Data := Rows.Add (G.Data, Encode_Row (A (A'First + (I - 1)), B));
         pragma Loop_Invariant (Rows.Length (G.Data) = To_Big_Integer (I));
         pragma
           Loop_Invariant
             (for all K in 1 .. I =>
                (for all J in 1 .. B'Length =>
                   Equal_At (G, To_Big_Integer (K), To_Big_Integer (J))
                   = (A (A'First + (K - 1)) = B (B'First + (J - 1)))));
      end loop;
      return G;
   end Encode;

   procedure Lemma_Match (A, B : Sequence; I, J : Positive)
   with
     Ghost => Static,
     Pre   => I <= A'Length and J <= B'Length,
     Post  =>
       Equal_At (Encode (A, B), To_Big_Integer (I), To_Big_Integer (J))
       = (A (A'First + (I - 1)) = B (B'First + (J - 1)))
   is
   begin
      null;
   end Lemma_Match;

   procedure Lemma_Optimum (A, B : Sequence; I, J : Count) is
   begin
      if I > 0 and J > 0 then
         Lemma_Match (A, B, I, J);
         Lemma_Optimum (A, B, I - 1, J);
         Lemma_Optimum (A, B, I, J - 1);
         Lemma_Optimum (A, B, I - 1, J - 1);
      end if;
   end Lemma_Optimum;

   procedure Lemma_Remaining (A, B : Sequence; I, J : Count) is
   begin
      if I < A'Length and J < B'Length then
         Lemma_Match (A, B, I + 1, J + 1);
         Lemma_Remaining (A, B, I + 1, J);
         Lemma_Remaining (A, B, I, J + 1);
         Lemma_Remaining (A, B, I + 1, J + 1);
      end if;
   end Lemma_Remaining;

   procedure Lemma_Crossing (A, B : Sequence; X, J : Count; Keep : Boolean) is
   begin
      if J > 0 then
         Lemma_Match (A, B, X, J);
      end if;
      if Cuts.Eligible (A, B, X, J, Keep) then
         Lemma_Remaining (A, B, X, J);
         Lemma_Optimum (A, B, X - 1, (if Keep then J - 1 else J));
      end if;
   end Lemma_Crossing;

   procedure Lemma_Exact
     (A, B : Sequence; X, J : Count; Distance : Natural; C : Cuts.Crossing) is
   begin
      Lemma_Crossing (A, B, X, J, False);
      Lemma_Crossing (A, B, X, J, True);
   end Lemma_Exact;
end Grid_Bridge;
