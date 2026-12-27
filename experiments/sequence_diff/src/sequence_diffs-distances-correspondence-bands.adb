package body Sequence_Diffs.Distances.Correspondence.Bands
  with SPARK_Mode
is
   function Get (Map : Band; X : Positive; J : Count) return Crossing
   is (if J - X in Map'Range (2)
       then Map (X, J - X).Flags
       else (False, False));

   --  Gap is the signed length difference still to be paid on the
   --  opposite side of a cell. Discard costs that cannot finish in D.
   subtype Offset is Integer range -Max_Length .. Max_Length;
   function Clip (Cost : Natural; Gap : Offset; D : Depth) return Score
   is (if Cost > D - abs Gap then Score (D + 1) else Score (Cost));

   function Step
     (Vertical, Horizontal, Pair : Score;
      Penalty                    : Natural;
      Gap                        : Offset;
      D                          : Depth) return Score
   is (Clip
         (Natural'Min
            (1 + Natural (Score'Min (Vertical, Horizontal)),
             Natural (Pair) + Penalty),
          Gap,
          D))
   with Pre => Penalty <= 2;

   --  Each unit edit can shrink the opposite gap by at most one.
   --  Thus pruning before a step gives the same result as pruning after.
   procedure Lemma_Step (V, H, P, Penalty : Natural; Gap : Offset; D : Depth)
   with
     Ghost,
     Pre  =>
       V <= 2 * Max_Length
       and then H <= 2 * Max_Length
       and then P <= 2 * Max_Length
       and then Penalty <= 2
       and then Gap in -Max_Length + 1 .. Max_Length - 1,
     Post =>
       Step
         (Clip (V, Gap - 1, D),
          Clip (H, Gap + 1, D),
          Clip (P, Gap, D),
          Penalty,
          Gap,
          D)
       = Clip (Natural'Min (1 + Natural'Min (V, H), P + Penalty), Gap, D)
   is
   begin
      null;
   end Lemma_Step;

   function Flags
     (A, B                : Sequence;
      X                   : Positive;
      J                   : Count;
      Above, Pair, Suffix : Score;
      D                   : Depth) return Crossing
   with
     Pre  =>
       (Static =>
          X <= Max_Length
          and then Eligible (A, B, X, J, False)
          and then Above
                   = Clip
                       (Optimum (A, B, X - 1, J, Insert_Delete),
                        (B'Length - J) - (A'Length - X + 1),
                        D)
          and then (if J > 0
                    then
                      Pair
                      = Clip
                          (Optimum (A, B, X - 1, J - 1, Insert_Delete),
                           (B'Length - J) - (A'Length - X),
                           D))
          and then Suffix = Clip (Remaining (A, B, X, J), J - X, D)),
     Post => Exact (A, B, X, J, D, Flags'Result)
   is
   begin
      return
        (Delete => Natural (Above) + 1 + Natural (Suffix) = D,
         Keep   =>
           Eligible (A, B, X, J, True)
           and then Natural (Pair) + Natural (Suffix) = D);
   end Flags;

   --  Outside the stored diagonals the length differences alone
   --  exceed the entire edit budget, even for a matching pair.
   procedure Outside (A, B : Sequence; I : Positive; J : Count; D : Depth)
   with
     Ghost,
     Pre  =>
       I <= Max_Length
       and then Eligible (A, B, I, J, False)
       and then abs (I - J) + abs ((A'Length - I) - (B'Length - J)) > D,
     Post => Exact (A, B, I, J, D, (False, False))
   is
   begin
      null;
   end Outside;

   procedure Complete_Row
     (A, B : Sequence; Map : Band; I : Positive; D : Depth)
   with
     Ghost,
     Pre  =>
       In_Range (A, B)
       and then I <= A'Length
       and then I in Map'Range (1)
       and then 0 in Map'Range (2)
       and then A'Length + Map'First (2) = B'Length - Map'Last (2)
       and then D = Map'Last (2) - Map'First (2)
       and then (for all K in
                   Integer'Max (-I, Map'First (2))
                   .. Integer'Min (B'Length - I, Map'Last (2)) =>
                   Exact (A, B, I, I + K, D, Map (I, K).Flags)),
     Post =>
       (for all J in 0 .. B'Length => Exact (A, B, I, J, D, Get (Map, I, J)))
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Exact);
   begin
      for J in 0 .. B'Length loop
         if J - I not in Map'Range (2) then
            Outside (A, B, I, J, D);
         else
            pragma
              Assert (Exact (A, B, I, I + (J - I), D, Map (I, J - I).Flags));
         end if;
         pragma
           Loop_Invariant
             (for all Y in 0 .. J => Exact (A, B, I, Y, D, Get (Map, I, Y)));
      end loop;
   end Complete_Row;

   procedure Complete (A, B : Sequence; Map : Band; D : Depth)
   with
     Ghost,
     Pre  =>
       In_Range (A, B)
       and then Map'First (1) = 0
       and then Map'Last (1) = A'Length
       and then 0 in Map'Range (2)
       and then A'Length + Map'First (2) = B'Length - Map'Last (2)
       and then D = Map'Last (2) - Map'First (2)
       and then (for all I in 1 .. A'Length =>
                   (for all K in
                      Integer'Max (-I, Map'First (2))
                      .. Integer'Min (B'Length - I, Map'Last (2)) =>
                      Exact (A, B, I, I + K, D, Map (I, K).Flags))),
     Post =>
       (for all I in 1 .. A'Length =>
          (for all J in 0 .. B'Length =>
             Exact (A, B, I, J, D, Get (Map, I, J))))
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Exact);
   begin
      for I in 1 .. A'Length loop
         Complete_Row (A, B, Map, I, D);
         pragma
           Loop_Invariant
             (for all X in 1 .. I =>
                (for all J in 0 .. B'Length =>
                   Exact (A, B, X, J, D, Get (Map, X, J))));
      end loop;
   end Complete;

   procedure Analyze_Band (A, B : Sequence; Map : out Band) is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Exact);
      N        : constant Count := A'Length;
      M        : constant Count := B'Length;
      L        : constant Diagonal := Map'First (2);
      R        : constant Diagonal := Map'Last (2);
      D        : constant Depth := R - L;
      Infinity : constant Score := Score (D + 1);
      function Low (I : Count) return Integer
      is (Integer'Max (L, -I));
      function High (I : Count) return Integer
      is (Integer'Min (R, M - I));

      function F (I, J : Count) return Score
      is (Clip (Optimum (A, B, I, J, Insert_Delete), (M - J) - (N - I), D))
      with Ghost, Pre => I <= N and then J <= M;
      function G (I, J : Count) return Score
      is (Clip (Remaining (A, B, I, J), J - I, D))
      with Ghost, Pre => I <= N and then J <= M;

      --  Store the clipped prefix cost on each diagonal. The bottom
      --  row has no outgoing crossings, so only rows 0 .. N-1 are read.
      procedure Forward
      with
        Pre  =>
          In_Range (A, B)
          and then N + L = M - R
          and then Map'First (1) = 0
          and then Map'Last (1) = N,
        Post =>
          (for all X in 0 .. N =>
             (for all K in Low (X) .. High (X) =>
                Map (X, K).Prefix = F (X, X + K)))
      is
         J                  : Count;
         Above, Left, Value : Score;
         Penalty            : Natural;
      begin
         for I in 0 .. N loop
            pragma
              Loop_Invariant
                (for all X in 0 .. I - 1 =>
                   (for all K in Low (X) .. High (X) =>
                      Map (X, K).Prefix = F (X, X + K)));
            Left := Infinity;
            for K in Low (I) .. High (I) loop
               pragma
                 Loop_Invariant
                   (for all X in 0 .. I - 1 =>
                      (for all T in Low (X) .. High (X) =>
                         Map (X, T).Prefix = F (X, X + T)));
               pragma
                 Loop_Invariant
                   (for all T in Low (I) .. K - 1 =>
                      Map (I, T).Prefix = F (I, I + T));
               pragma
                 Loop_Invariant (if I + K > 0 then Left = F (I, I + K - 1));
               J := I + K;
               if I = 0 or J = 0 then
                  Value := Clip (I + J, (M - J) - (N - I), D);
               else
                  Above :=
                    (if K < R then Map (I - 1, K + 1).Prefix else Infinity);
                  pragma Assert (Above = F (I - 1, J));
                  pragma Assert (Map (I - 1, K).Prefix = F (I - 1, J - 1));
                  Penalty :=
                    Diagonal_Cost
                      (A (A'First + (I - 1)),
                       B (B'First + (J - 1)),
                       Insert_Delete);
                  Lemma_Step
                    (Optimum (A, B, I - 1, J, Insert_Delete),
                     Optimum (A, B, I, J - 1, Insert_Delete),
                     Optimum (A, B, I - 1, J - 1, Insert_Delete),
                     Penalty,
                     (M - J) - (N - I),
                     D);
                  Value :=
                    Step
                      (Above,
                       Left,
                       Map (I - 1, K).Prefix,
                       Penalty,
                       (M - J) - (N - I),
                       D);
               end if;
               pragma Assert (Value = F (I, J));
               Map (I, K).Prefix := Value;
               Left := Value;
            end loop;
         end loop;
      end Forward;

      type Scores is array (L .. R) of Score;

      --  Consume suffix costs from right to left. K-1 and K still
      --  belong to the following row when the current cell is visited.
      procedure Retreat (I : Positive; Row : in out Scores)
      with
        Pre  =>
          In_Range (A, B)
          and then I <= N
          and then N + L = M - R
          and then (if I < N
                    then
                      (for all K in Low (I + 1) .. High (I + 1) =>
                         Row (K) = G (I + 1, I + 1 + K))),
        Post => (for all K in Low (I) .. High (I) => Row (K) = G (I, I + K))
      is
         Below, Right, Value : Score;
         J                   : Count;
         Penalty             : Natural;
      begin
         Right := Infinity;
         for K in reverse Low (I) .. High (I) loop
            pragma
              Loop_Invariant
                (if I < N
                   then
                     (for all T in
                        Low (I + 1) .. Integer'Min (K, High (I + 1)) =>
                        Row (T) = G (I + 1, I + 1 + T)));
            pragma
              Loop_Invariant
                (for all T in K + 1 .. High (I) => Row (T) = G (I, I + T));
            pragma Loop_Invariant (if I + K < M then Right = G (I, I + K + 1));
            J := I + K;
            if I = N or J = M then
               Value := Clip ((N - I) + (M - J), K, D);
            else
               Below := (if K > L then Row (K - 1) else Infinity);
               pragma Assert (Below = G (I + 1, J));
               pragma Assert (Row (K) = G (I + 1, J + 1));
               Penalty :=
                 Diagonal_Cost
                   (A (A'First + I), B (B'First + J), Insert_Delete);
               Lemma_Step
                 (Remaining (A, B, I + 1, J),
                  Remaining (A, B, I, J + 1),
                  Remaining (A, B, I + 1, J + 1),
                  Penalty,
                  K,
                  D);
               Value := Step (Below, Right, Row (K), Penalty, K, D);
            end if;
            pragma Assert (Value = G (I, J));
            Row (K) := Value;
            Right := Value;
         end loop;
      end Retreat;

      procedure Backward
      with
        Pre  =>
          In_Range (A, B)
          and then N + L = M - R
          and then Map'First (1) = 0
          and then Map'Last (1) = N
          and then (for all X in 0 .. N =>
                      (for all K in Low (X) .. High (X) =>
                         Map (X, K).Prefix = F (X, X + K))),
        Post =>
          (for all I in 1 .. N =>
             (for all K in Low (I) .. High (I) =>
                Exact (A, B, I, I + K, D, Map (I, K).Flags)))
      is
         pragma
           Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Exact);
         Row   : Scores := [others => Infinity];
         Above : Score;
         J     : Count;
      begin
         for I in reverse 1 .. N loop
            pragma
              Loop_Invariant
                (for all X in 0 .. I - 1 =>
                   (for all K in Low (X) .. High (X) =>
                      Map (X, K).Prefix = F (X, X + K)));
            pragma
              Loop_Invariant
                (if I < N
                   then
                     (for all K in Low (I + 1) .. High (I + 1) =>
                        Row (K) = G (I + 1, I + 1 + K)));
            pragma
              Loop_Invariant
                (for all X in I + 1 .. N =>
                   (for all T in Low (X) .. High (X) =>
                      Exact (A, B, X, X + T, D, Map (X, T).Flags)));
            Retreat (I, Row);
            for K in Low (I) .. High (I) loop
               pragma
                 Loop_Invariant
                   (for all X in 0 .. I - 1 =>
                      (for all T in Low (X) .. High (X) =>
                         Map (X, T).Prefix = F (X, X + T)));
               pragma
                 Loop_Invariant
                   (for all X in I + 1 .. N =>
                      (for all T in Low (X) .. High (X) =>
                         Exact (A, B, X, X + T, D, Map (X, T).Flags)));
               pragma
                 Loop_Invariant
                   (for all T in Low (I) .. K - 1 =>
                      Exact (A, B, I, I + T, D, Map (I, T).Flags));
               J := I + K;
               if K < R then
                  Above := Map (I - 1, K + 1).Prefix;
                  pragma Assert (Above = F (I - 1, I - 1 + (K + 1)));
               else
                  Above := Infinity;
               end if;
               pragma Assert (Above = F (I - 1, J));
               pragma
                 Assert
                   (if J > 0 then Map (I - 1, K).Prefix = F (I - 1, J - 1));
               Map (I, K).Flags :=
                 Flags (A, B, I, J, Above, Map (I - 1, K).Prefix, Row (K), D);
            end loop;
            pragma
              Assert
                (for all T in Low (I) .. High (I) =>
                   Exact (A, B, I, I + T, D, Map (I, T).Flags));
            pragma
              Assert
                (for all X in I .. N =>
                   (for all T in Low (X) .. High (X) =>
                      Exact (A, B, X, X + T, D, Map (X, T).Flags)));
         end loop;
      end Backward;
   begin
      Map := [others => [others => (Infinity, (False, False))]];
      Forward;
      Backward;
      Complete (A, B, Map, Map'Length (2) - 1);
   end Analyze_Band;
end Sequence_Diffs.Distances.Correspondence.Bands;
