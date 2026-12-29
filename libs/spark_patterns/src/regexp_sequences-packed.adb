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

   procedure Lemma_Move
     (Code  : Symbols;
      A     : P.Frontier;
      Model : Tokens.Sequence;
      Row   : Bits.Sequence;
      Input : Inputs.Sequence;
      N     : Big_Positive)
   is
      C    : constant Character := Inputs.Get (Input, N);
      Next : constant P.Frontier := P.Move (Code, A, C);

      --  The partial row includes the start bit at slot one. Its exact
      --  length determines where the next append will put the new bit.
      procedure Lemma_Build (I : Natural)
      with
        Pre                =>
          Same_Code (Code, Model)
          and then Same_Row (Code, A, Row)
          and then N <= Inputs.Length (Input)
          and then I <= Code'Length,
        Post               =>
          (declare
             R : constant Bits.Sequence :=
               Build_Row (Model, Row, Input, N, To_Big_Integer (I));
           begin
             Bits.Length (R) = To_Big_Integer (I) + 1
             and then (for all J in 0 .. I =>
                         Next (J / P.Width) (J mod P.Width)
                         = Active (R, To_Big_Integer (J)))),
        Subprogram_Variant => (Decreases => I);

      procedure Lemma_Build (I : Natural) is
      begin
         if I > 0 then
            Lemma_Build (I - 1);
         end if;
         Lemma_Step (Code, A, Model, Row, C, I / P.Width, I mod P.Width);
      end Lemma_Build;
   begin
      Lemma_Build (Code'Length);
   end Lemma_Move;

   procedure Lemma_Reached
     (Code  : Symbols;
      Text  : String;
      Model : Tokens.Sequence;
      Input : Inputs.Sequence;
      N     : Natural) is
   begin
      if N > 0 then
         Lemma_Reached (Code, Text, Model, Input, N - 1);
         Lemma_Move
           (Code,
            P.Reached (Code, Text, N - 1),
            Model,
            Reached (Model, Input, To_Big_Integer (N - 1)),
            Input,
            To_Big_Integer (N));
      end if;
   end Lemma_Reached;

   procedure Lemma_Accepting
     (Code  : Symbols;
      A     : P.Frontier;
      Model : Tokens.Sequence;
      Row   : Bits.Sequence) is
   begin
      Regexp_Positions.Lemma_Project (Code, A, Model, Row, 0, 0);
   end Lemma_Accepting;

   function Encode_Token (X : Symbol) return Token
   with Post => Same_Token (X, Encode_Token'Result)
   is
      Set : Bits.Sequence := Bits.Empty_Sequence;
   begin
      for C in Character loop
         Set := Bits.Add (Set, Pattern_Bytes.Contains (X.Bytes, C));
         pragma
           Loop_Invariant
             (Bits.Length (Set) = To_Big_Integer (Character'Pos (C)) + 1);
         pragma
           Loop_Invariant
             (for all D in Character'First .. C =>
                Contains (Set, D) = Pattern_Bytes.Contains (X.Bytes, D));
      end loop;
      return (X.Op, X.Repeat, Set);
   end Encode_Token;

   function Encode_Code (Code : Symbols) return Tokens.Sequence is
      Model : Tokens.Sequence := Tokens.Empty_Sequence;
   begin
      for I in Code'Range loop
         Model := Tokens.Add (Model, Encode_Token (Code (I)));
         pragma Loop_Invariant (Tokens.Length (Model) = To_Big_Integer (I));
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Same_Token (Code (J), Tokens.Get (Model, To_Big_Integer (J))));
      end loop;
      return Model;
   end Encode_Code;

   function Encode_Text (Text : String) return Inputs.Sequence is
      Input : Inputs.Sequence := Inputs.Empty_Sequence;
   begin
      for N in 1 .. Text'Length loop
         Input := Inputs.Add (Input, Text (Text'First + (N - 1)));
         pragma Loop_Invariant (Inputs.Length (Input) = To_Big_Integer (N));
         pragma
           Loop_Invariant
             (for all J in 1 .. N =>
                Text (Text'First + (J - 1))
                = Inputs.Get (Input, To_Big_Integer (J)));
      end loop;
      return Input;
   end Encode_Text;

   procedure Lemma_Language (Code : Symbols; Text : String) is
      Model : constant Tokens.Sequence := Encode_Code (Code);
      Input : constant Inputs.Sequence := Encode_Text (Text);
   begin
      Lemma_Reached (Code, Text, Model, Input, Text'Length);
      Lemma_Accepting
        (Code,
         P.Reached (Code, Text, Text'Length),
         Model,
         Reached (Model, Input, Inputs.Length (Input)));
   end Lemma_Language;
end Regexp_Sequences.Packed;
