with Pattern_Bytes;
with Regexp_Positions;

--  Relate the packed matcher to the sequence model from parsed tokens
--  through whole-string acceptance. Text may have any lower bound.

package Regexp_Sequences.Packed
  with SPARK_Mode, Always_Terminates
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

   function Same_Text (Text : String; Input : Inputs.Sequence) return Boolean
   is (Inputs.Length (Input) = To_Big_Integer (Text'Length)
       and then (for all N in 1 .. Text'Length =>
                   Text (Text'First + (N - 1))
                   = Inputs.Get (Input, To_Big_Integer (N))));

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

   procedure Lemma_Move
     (Code  : Symbols;
      A     : P.Frontier;
      Model : Tokens.Sequence;
      Row   : Bits.Sequence;
      Input : Inputs.Sequence;
      N     : Big_Positive)
   with
     Global => null,
     Pre    =>
       Same_Code (Code, Model)
       and then Same_Row (Code, A, Row)
       and then N <= Inputs.Length (Input),
     Post   =>
       Same_Row
         (Code,
          P.Move (Code, A, Inputs.Get (Input, N)),
          Build_Row (Model, Row, Input, N, Tokens.Length (Model)));

   procedure Lemma_Reached
     (Code  : Symbols;
      Text  : String;
      Model : Tokens.Sequence;
      Input : Inputs.Sequence;
      N     : Natural)
   with
     Global             => null,
     Pre                =>
       Same_Code (Code, Model)
       and then Same_Text (Text, Input)
       and then N <= Text'Length,
     Post               =>
       Same_Row
         (Code,
          P.Reached (Code, Text, N),
          Reached (Model, Input, To_Big_Integer (N))),
     Subprogram_Variant => (Decreases => N);

   procedure Lemma_Accepting
     (Code  : Symbols;
      A     : P.Frontier;
      Model : Tokens.Sequence;
      Row   : Bits.Sequence)
   with
     Global => null,
     Pre    => Same_Code (Code, Model) and then Same_Row (Code, A, Row),
     Post   =>
       P.Accepting (Code, A) = Accepting (Model, Row, Project (Model, Row, 0));

   --  Construct witnesses for both input relations, so callers of the
   --  language theorem need only supply the original parsed code and text.
   function Encode_Code (Code : Symbols) return Tokens.Sequence
   with Pre => Code'First = 1, Post => Same_Code (Code, Encode_Code'Result);

   function Encode_Text (Text : String) return Inputs.Sequence
   with Post => Same_Text (Text, Encode_Text'Result);

   procedure Lemma_Language (Code : Symbols; Text : String)
   with
     Global => null,
     Pre    => Code'First = 1,
     Post   =>
       P.Language (Code, Text)
       = Language (Encode_Code (Code), Encode_Text (Text));
end Regexp_Sequences.Packed;
