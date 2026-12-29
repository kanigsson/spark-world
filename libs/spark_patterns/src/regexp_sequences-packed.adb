with Regexp_Positions.Lemma_Project;

package body Regexp_Sequences.Packed
  with SPARK_Mode
is
   procedure Lemma_Step
     (Code  : Symbols;
      A     : P.Frontier;
      Model : Tokens.Sequence;
      Row   : Bits.Sequence;
      C     : Character;
      B     : P.Chunk;
      J     : P.Bit) is
   begin
      Regexp_Positions.Lemma_Project (Code, A, Model, Row, B, J);
      pragma
        Assert
          (P.Letters (Code, C, B) (J)
             = Test (Model, C, To_Big_Integer (B * P.Width + J)));
   end Lemma_Step;
end Regexp_Sequences.Packed;
