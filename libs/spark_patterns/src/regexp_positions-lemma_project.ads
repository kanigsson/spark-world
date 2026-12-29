with SPARK.Big_Integers; use SPARK.Big_Integers;
with Regexp_Effects.Packed;
use type Regexp_Effects.Effect;
with Regexp_Sequences.Packed;

--  Observe the packed traversal at one arbitrary output bit. The incoming
--  frontier need not be reachable, and the tokens need not be balanced.

procedure Regexp_Positions.Lemma_Project
  (Code  : Symbols;
   A     : Frontier;
   Model : Regexp_Sequences.Tokens.Sequence;
   Row   : Regexp_Sequences.Bits.Sequence;
   B     : Chunk;
   J     : Bit)
with
  SPARK_Mode,
  Always_Terminates,
  Ghost  => Static,
  Global => null,
  Pre    =>
    Regexp_Sequences.Packed.Same_Code (Code, Model)
    and then Regexp_Sequences.Packed.Same_Row (Code, A, Row)
    and then B in A'Range,
  Post   =>
    Regexp_Effects.Packed.Observe (Project (Code, A, B), J)
    = Regexp_Sequences.Project (Model, Row, To_Big_Integer (B * Width + J));
