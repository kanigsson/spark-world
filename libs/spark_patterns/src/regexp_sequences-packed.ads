with Pattern_Bytes;
with Regexp_Effects.Packed;
with Regexp_Positions;

--  Check the pointwise transition against the Ada word operations.
--  The Lean correspondence constructs the encoding for all tokens and
--  proves agreement of the complete frontier at every input prefix.

package Regexp_Sequences.Packed
  with SPARK_Mode
is
   package P renames Regexp_Positions;

   function Same_Token (X : Symbol; Y : Token) return Boolean
   is (X.Op = Y.Op
       and X.Repeat = Y.Repeat
       and (for all C in Character =>
              Pattern_Bytes.Contains (X.Bytes, C)
              = Contains (Y.Bytes, To_Big_Integer (Character'Pos (C)))));

   function Same_Code (Code : Symbols; Model : Tokens.Sequence) return Boolean
   is (Code'First = 1
       and then Tokens.Length (Model) = To_Big_Integer (Code'Length)
       and then (for all I in Code'Range =>
                   Same_Token
                     (Code (I), Tokens.Get (Model, To_Big_Integer (I)))));

   --  Project already accounts for the incoming leaf bits. Beyond its
   --  result, the only incoming bit needed by Delta_Word is position zero.
   procedure Lemma_Step
     (Code  : Symbols;
      A     : P.Frontier;
      Model : Tokens.Sequence;
      Row   : Bits.Sequence;
      C     : Character;
      B     : P.Chunk;
      J     : P.Bit)
   with
     Global => null,
     Pre    =>
       P.Fits (Code, A)
       and then B in A'Range
       and then Same_Code (Code, Model)
       and then Active (Row, 0) = A (0) (0),
     Post   =>
       P.Delta_Word (Code, A, C, B) (J)
       = Next_Bit
           (Model,
            Row,
            Regexp_Effects.Packed.Observe (P.Project (Code, A, B), J),
            To_Big_Integer (Character'Pos (C)),
            To_Big_Integer (B * P.Width + J));
private
   procedure Lemma_Step
     (Code  : Symbols;
      A     : P.Frontier;
      Model : Tokens.Sequence;
      Row   : Bits.Sequence;
      C     : Character;
      B     : P.Chunk;
      J     : P.Bit)
   is null;
end Regexp_Sequences.Packed;
