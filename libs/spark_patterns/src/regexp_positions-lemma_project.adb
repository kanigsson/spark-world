with SPARK.Big_Integers;      use SPARK.Big_Integers;
with Regexp_Effects.Packed;   use Regexp_Effects.Packed;
with Regexp_Sequences.Packed; use Regexp_Sequences.Packed;

procedure Regexp_Positions.Lemma_Project
  (Code  : Symbols;
   A     : Frontier;
   Model : Regexp_Sequences.Tokens.Sequence;
   Row   : Regexp_Sequences.Bits.Sequence;
   B     : Chunk;
   J     : Bit)
with SPARK_Mode
is
   package S renames Regexp_Sequences;
   K : constant Big_Natural := To_Big_Integer (B * Width + J);

   procedure Lemma_Leaf (I : Positive)
   with
     Pre  => Same_Row (Code, A, Row) and then I in Code'Range,
     Post =>
       Observe (Leaf (I, A, B), J)
       = Regexp_Effects.Leaf
           (K = To_Big_Integer (I), S.Active (Row, To_Big_Integer (I)))
   is
   begin
      null;
   end Lemma_Leaf;

   --  Agreement includes the position where the parent will resume.
   function Agrees (Offset : Natural; Sum, Term : Effect) return Boolean
   is (declare
         X : constant Fragment := Denotation (Code, A, B, Offset, Sum, Term);
         Y : constant S.Fragment :=
           S.Denotation
             (Model,
              Row,
              K,
              To_Big_Integer (Offset),
              Observe (Sum, J),
              Observe (Term, J));
       begin
         Observe (X.Value, J) = Y.Value
         and To_Big_Integer (X.Through) = Y.Through)
   with
     Pre =>
       Fits (Code, A) and then B in A'Range and then Offset <= Code'Length;

   procedure Lemma_Denotation (Offset : Natural; Sum, Term : Effect)
   with
     Pre                =>
       Same_Code (Code, Model)
       and then Same_Row (Code, A, Row)
       and then B in A'Range
       and then Offset <= Code'Length,
     Post               => Agrees (Offset, Sum, Term),
     Subprogram_Variant => (Increases => Offset);

   procedure Lemma_Denotation (Offset : Natural; Sum, Term : Effect) is
   begin
      if Offset = Code'Length then
         return;
      end if;
      declare
         I : constant Positive := Offset + 1;
         T : constant Symbol := Code (I);
      begin
         pragma
           Assert (Same_Token (T, S.Tokens.Get (Model, To_Big_Integer (I))));
         case T.Op is
            when Letter =>
               Lemma_Leaf (I);
               Lemma_Denotation
                 (I, Sum, Join (Term, Multiply (Leaf (I, A, B), T.Repeat)));
               pragma Assert (Agrees (Offset, Sum, Term));

            when Open   =>
               --  By induction both children consume the same tokens. The
               --  packed child reaches at least I, so the sequence model's
               --  Max (I, Child.Through) resumes at precisely Child.Through.
               Lemma_Denotation (I, None, Epsilon);
               declare
                  Child : constant Fragment :=
                    Denotation (Code, A, B, I, None, Epsilon);
               begin
                  Lemma_Denotation
                    (Child.Through, Sum, Join (Term, Child.Value));
               end;
               pragma Assert (Agrees (Offset, Sum, Term));

            when Close  =>
               null;

            when Bar    =>
               Lemma_Denotation (I, Choose (Sum, Term), Epsilon);
         end case;
      end;
   end Lemma_Denotation;
begin
   Lemma_Denotation (0, None, Epsilon);
   Lemma_Root (Code, A, B);
end Regexp_Positions.Lemma_Project;
