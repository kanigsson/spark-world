generic
package Sequence_Diffs.Alignments with SPARK_Mode, Pure is
   type Algorithm is (Needleman_Wunsch, Smith_Waterman);
   type Scoring is record
      Match       : Integer := 1;
      Mismatch    : Integer := -1;
      Gap_Penalty : Natural := 1;
   end record;
   subtype Score is Long_Long_Integer;
   type Position is record
      X, Y : Count;
   end record;
   type Move is (Pair, Delete, Insert);
   type Moves is array (Positive range <>) of Move;
   type Alignment is record
      Start, Finish : Position; -- counts consumed in each sequence
      Value         : Score;
      First         : Positive; -- first used slot in the caller's move buffer
   end record;

   function Inside (A, B : Sequence; P : Position) return Boolean
   is (P.X <= A'Length and then P.Y <= B'Length);
   function Pair_Score
     (A, B : Sequence; P : Position; Weights : Scoring) return Score
   is (if A (A'First + (P.X - 1)) = B (B'First + (P.Y - 1))
       then Score (Weights.Match)
       else Score (Weights.Mismatch))
   with Pre => Inside (A, B, P) and then P.X > 0 and then P.Y > 0;

   --  Best score of any alignment ending at P. Local alignment may restart
   --  at every point, including either boundary.
   function Best_End
     (A, B : Sequence; P : Position; Method : Algorithm; Weights : Scoring)
      return Score
   is (Score'Max
         ((if Method = Smith_Waterman or else P = (0, 0)
           then 0
           else Score'First),
          Score'Max
            ((if P.X > 0
              then
                Best_End (A, B, (P.X - 1, P.Y), Method, Weights)
                - Score (Weights.Gap_Penalty)
              else Score'First),
             Score'Max
               ((if P.Y > 0
                 then
                   Best_End (A, B, (P.X, P.Y - 1), Method, Weights)
                   - Score (Weights.Gap_Penalty)
                 else Score'First),
                (if P.X > 0 and then P.Y > 0
                 then
                   Best_End (A, B, (P.X - 1, P.Y - 1), Method, Weights)
                   + Pair_Score (A, B, P, Weights)
                 else Score'First)))))
   with
     Ghost,
     Pre                => Inside (A, B, P),
     Post               =>
       Best_End'Result
       in -(Score (P.X + P.Y) * 2**31) .. Score (P.X + P.Y) * 2**31,
     Subprogram_Variant => (Decreases => P.X + P.Y);

   function Follows
     (A, B     : Sequence;
      Weights  : Scoring;
      From, To : Position;
      Path     : Moves;
      Value    : Score) return Boolean
   is (if Path'Length = 0
       then From = To and then Value = 0
       elsif not Inside (A, B, To)
         or else From.X > To.X
         or else From.Y > To.Y
         or else Value not in -(2**62) .. 2**62
       then False
       else
         (case Path (Path'First) is
            when Pair   =>
              From.X < To.X
              and then From.Y < To.Y
              and then Follows
                         (A,
                          B,
                          Weights,
                          (From.X + 1, From.Y + 1),
                          To,
                          Path (Path'First + 1 .. Path'Last),
                          Value
                          - Pair_Score
                              (A, B, (From.X + 1, From.Y + 1), Weights)),
            when Delete =>
              From.X < To.X
              and then Follows
                         (A,
                          B,
                          Weights,
                          (From.X + 1, From.Y),
                          To,
                          Path (Path'First + 1 .. Path'Last),
                          Value + Score (Weights.Gap_Penalty)),
            when Insert =>
              From.Y < To.Y
              and then Follows
                         (A,
                          B,
                          Weights,
                          (From.X, From.Y + 1),
                          To,
                          Path (Path'First + 1 .. Path'Last),
                          Value + Score (Weights.Gap_Penalty))))
   with
     Ghost,
     Pre                => Path'Last < Integer'Last,
     Subprogram_Variant => (Decreases => Path'Length);

   function Bounds_Rows
     (A, B    : Sequence;
      Method  : Algorithm;
      Weights : Scoring;
      Through : Integer;
      Value   : Score) return Boolean
   is (for all X in 0 .. Through =>
         (for all Y in 0 .. B'Length =>
            Best_End (A, B, (X, Y), Method, Weights) <= Value))
   with
     Ghost,
     Pre =>
       Through <= A'Length
       and then Through <= Max_Length
       and then B'Length <= Max_Length;

   procedure Align
     (A, B    : Sequence;
      Method  : Algorithm;
      Weights : Scoring;
      Path    : out Moves;
      Item    : out Alignment)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       A'Length <= Max_Length
       and then B'Length <= Max_Length
       and then Path'First = 1
       and then Path'Length = A'Length + B'Length,
     Post   =>
       Item.First in 1 .. Path'Length + 1
       and then Inside (A, B, Item.Finish)
       and then Follows
                  (A,
                   B,
                   Weights,
                   Item.Start,
                   Item.Finish,
                   Path (Item.First .. Path'Last),
                   Item.Value)
       and then Item.Value = Best_End (A, B, Item.Finish, Method, Weights)
       and then (if Method = Needleman_Wunsch
                 then
                   Item.Start = (0, 0)
                   and then Item.Finish = (A'Length, B'Length)
                 else
                   Bounds_Rows (A, B, Method, Weights, A'Length, Item.Value));
end Sequence_Diffs.Alignments;
