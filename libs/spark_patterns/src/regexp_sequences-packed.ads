with Pattern_Bytes;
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
              Pattern_Bytes.Contains (X.Bytes, C) = Contains (Y.Bytes, C)));

   function Same_Code (Code : Symbols; Model : Tokens.Sequence) return Boolean
   is (Code'First = 1
       and then Tokens.Length (Model) = To_Big_Integer (Code'Length)
       and then (for all I in Code'Range =>
                   Same_Token
                     (Code (I), Tokens.Get (Model, To_Big_Integer (I)))));

   --  Position zero is the start bit. Only token positions are read by
   --  the traversal, so no hypothesis is needed about word padding.
   function Same_Row
     (Code : Symbols; A : P.Frontier; Row : Bits.Sequence) return Boolean
   is (P.Fits (Code, A)
       and then (for all I in 0 .. Code'Length =>
                   A (I / P.Width) (I mod P.Width)
                   = Active (Row, To_Big_Integer (I))));

   --  Relate a complete transition at one bit, including the two
   --  independent projections of the incoming frontier.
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
       Same_Code (Code, Model)
       and then Same_Row (Code, A, Row)
       and then B in A'Range,
     Post   =>
       P.Delta_Word (Code, A, C, B) (J)
       = Next_Bit
           (Model,
            Row,
            Project (Model, Row, To_Big_Integer (B * P.Width + J)),
            C,
            To_Big_Integer (B * P.Width + J));
end Regexp_Sequences.Packed;
