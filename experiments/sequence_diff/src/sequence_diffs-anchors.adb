with Diff_Increasing;

package body Sequence_Diffs.Anchors
  with SPARK_Mode
is
   subtype Numbers is Diff_Increasing.Numbers;
   type Entry_Info is record
      Count, Last : Natural;
   end record;
   type Entries is array (Positive range <>) of Entry_Info;

   function Tallied
     (Text : Sequence; Id : Numbers; Lo, Hi : Natural; T : Entries)
      return Boolean
   is (for all K in Text'Range =>
         T (Id (K)).Count = Frequency (Text, Lo, Hi, Text (K))
         and then (if T (Id (K)).Count > 0
                   then
                     T (Id (K)).Last in Lo + 1 .. Hi
                     and then Text (T (Id (K)).Last) = Text (K))
         and then (if K > Lo and then K <= Hi
                   then
                     T (Id (K)).Count > 0
                     and then (if T (Id (K)).Count = 1
                               then T (Id (K)).Last = K)))
   with
     Ghost,
     Pre =>
       Classes.Equivalent (Text, Id)
       and then Lo <= Hi
       and then Hi <= Text'Length
       and then T'First = 1
       and then T'Last = Text'Last;

   procedure Tally
     (Text : Sequence; Id : Numbers; Lo, Hi : Natural; T : out Entries)
   with
     Pre  =>
       Classes.Equivalent (Text, Id)
       and then Lo <= Hi
       and then Hi <= Text'Length
       and then T'First = 1
       and then T'Last = Text'Last
       and then Text'Length <= 2 * Max_Length,
     Post => Tallied (Text, Id, Lo, Hi, T)
   is
   begin
      T := [others => (0, 0)];
      for I in Lo + 1 .. Hi loop
         pragma Loop_Invariant (Tallied (Text, Id, Lo, I - 1, T));
         T (Id (I)) := (T (Id (I)).Count + 1, I);
      end loop;
   end Tally;

   --  Target columns in source order, for exactly the unique common pairs.
   --  Number maps each such source position back to its candidate.
   procedure Candidates
     (Text               : Sequence;
      N                  : Count;
      Id                 : Numbers;
      L, R               : Entries;
      Rows, Cols, Number : out Numbers;
      Used               : out Natural)
   with
     Pre  =>
       Fits (Text, N)
       and then Classes.Equivalent (Text, Id)
       and then L'First = 1
       and then L'Last = Text'Last
       and then R'First = 1
       and then R'Last = Text'Last
       and then Tallied (Text, Id, 0, N, L)
       and then Tallied (Text, Id, N, Text'Last, R)
       and then Rows'First = 1
       and then Rows'Last = N
       and then Cols'First = 1
       and then Cols'Last = N
       and then Number'First = 1
       and then Number'Last = N,
     Post =>
       Used <= N
       and then (for all K in 1 .. Used =>
                   Rows (K) in 1 .. N
                   and then Cols (K) in 1 .. Text'Length - N
                   and then Unique_Pair (Text, N, (Rows (K), Cols (K)))
                   and then Number (Rows (K)) = K
                   and then (for all J in 1 .. K - 1 => Rows (J) < Rows (K)))
       and then (for all X in 1 .. N =>
                   (for all Y in 1 .. Text'Length - N =>
                      (if Unique_Pair (Text, N, (X, Y))
                       then
                         Number (X) in 1 .. Used
                         and then Rows (Number (X)) = X
                         and then Cols (Number (X)) = Y)))
   is
   begin
      Rows := [others => 0];
      Cols := [others => 0];
      Number := [others => 0];
      Used := 0;
      for I in 1 .. N loop
         pragma Loop_Invariant (Used < I);
         pragma
           Loop_Invariant
             (for all K in 1 .. Used =>
                Rows (K) in 1 .. I - 1
                and then Cols (K) in 1 .. Text'Length - N
                and then Unique_Pair (Text, N, (Rows (K), Cols (K)))
                and then Number (Rows (K)) = K
                and then (for all J in 1 .. K - 1 => Rows (J) < Rows (K)));
         pragma
           Loop_Invariant
             (for all X in 1 .. I - 1 =>
                (for all Y in 1 .. Text'Length - N =>
                   (if Unique_Pair (Text, N, (X, Y))
                    then
                      Number (X) in 1 .. Used
                      and then Rows (Number (X)) = X
                      and then Cols (Number (X)) = Y)));
         if L (Id (I)).Count = 1 and then R (Id (I)).Count = 1 then
            Used := Used + 1;
            Rows (Used) := I;
            Cols (Used) := R (Id (I)).Last - N;
            Number (I) := Used;
            pragma
              Assert
                (for all Y in 1 .. Text'Length - N =>
                   (if Text (I) = Text (N + Y)
                    then
                      Id (I) = Id (N + Y) and then R (Id (I)).Last = N + Y));
         end if;
      end loop;
   end Candidates;

   procedure Select_Unique
     (Text   : Sequence;
      N      : Count;
      List   : out Matches;
      Last   : out Natural;
      Levels : out Numbers)
   with
     Pre  =>
       Fits (Text, N)
       and then List'First = 1
       and then List'Last = N
       and then Levels'First = 1
       and then Levels'Last = N,
     Post =>
       Last <= N
       and then Chain (Text, N, List (1 .. Last))
       and then (for all K in 1 .. Last => Unique_Pair (Text, N, List (K)))
       and then (for all X in 1 .. N =>
                   (for all Y in 1 .. Text'Length - N =>
                      (if Unique_Pair (Text, N, (X, Y))
                       then
                         Levels (X) in 1 .. Last
                         and then (for all U in 1 .. X - 1 =>
                                     (for all V in 1 .. Y - 1 =>
                                        (if Unique_Pair (Text, N, (U, V))
                                         then Levels (U) < Levels (X)))))))
   is
      Id                 : Numbers (Text'Range);
      L, R               : Entries (Text'Range);
      Rows, Cols, Number : Numbers (1 .. N);
      Chosen, Pile       : Numbers (1 .. N) := [others => 0];
      Used               : Natural;
   begin
      Classes.Classify (Text, Id);
      Tally (Text, Id, 0, N, L);
      Tally (Text, Id, N, Text'Last, R);
      Candidates (Text, N, Id, L, R, Rows, Cols, Number, Used);
      Diff_Increasing.Longest
        (Cols (1 .. Used), Chosen (1 .. Used), Pile (1 .. Used), Last);
      pragma Assert (for all K in 1 .. Used => Number (Rows (K)) = K);
      Levels := [others => 0];
      for K in 1 .. Used loop
         Levels (Rows (K)) := Pile (K);
         pragma
           Loop_Invariant
             (for all J in 1 .. K => Levels (Rows (J)) = Pile (J));
      end loop;
      List := [others => (1, 1)];
      for K in 1 .. Last loop
         List (K) := (Rows (Chosen (K)), Cols (Chosen (K)));
         pragma
           Assert
             (if K > 1
                then
                  Rows (Chosen (K - 1)) < Rows (Chosen (K))
                  and then Cols (Chosen (K - 1)) < Cols (Chosen (K)));
         pragma
           Loop_Invariant
             (for all J in 1 .. K =>
                List (J) = (Rows (Chosen (J)), Cols (Chosen (J))));
         pragma Loop_Invariant (Chain (Text, N, List (1 .. K)));
      end loop;
   end Select_Unique;

   type Seed is record
      X, Y, Rarity : Natural;
   end record;

   function Pick
     (Text : Sequence; N : Count; Id : Numbers; L : Entries) return Seed
   with
     Pre  =>
       Fits (Text, N)
       and then Classes.Equivalent (Text, Id)
       and then L'First = 1
       and then L'Last = Text'Last
       and then Tallied (Text, Id, 0, N, L),
     Post =>
       Pick'Result.Rarity in 1 .. Max_Occurrences + 1
       and then (if Pick'Result.Rarity <= Max_Occurrences
                 then
                   Pick'Result.X in 1 .. N
                   and then Pick'Result.Y in N + 1 .. Text'Last
                   and then Text (Pick'Result.X) = Text (Pick'Result.Y)
                   and then Rare (Text, N, Pick'Result.Y)
                   and then Frequency (Text, 0, N, Text (Pick'Result.Y))
                            = Pick'Result.Rarity)
       and then (for all J in N + 1 .. Text'Last =>
                   (if L (Id (J)).Count > 0
                    then Pick'Result.Rarity <= L (Id (J)).Count))
   is
      Best : Seed := (0, 0, Max_Occurrences + 1);
   begin
      for J in N + 1 .. Text'Last loop
         if L (Id (J)).Count in 1 .. Best.Rarity - 1 then
            Best := (L (Id (J)).Last, J, L (Id (J)).Count);
         end if;
         pragma
           Loop_Invariant
             (Best.Rarity in 1 .. Max_Occurrences + 1
                and then (if Best.Rarity > Max_Occurrences then Best.Y = 0));
         pragma
           Loop_Invariant
             (if Best.Rarity <= Max_Occurrences
                then
                  Best.X in 1 .. N
                  and then Best.Y in N + 1 .. J
                  and then Text (Best.X) = Text (Best.Y)
                  and then Frequency (Text, 0, N, Text (Best.Y))
                           = Best.Rarity);
         pragma
           Loop_Invariant
             (for all K in N + 1 .. J =>
                (if L (Id (K)).Count > 0
                 then
                   Best.Rarity <= L (Id (K)).Count
                   and then (if K < Best.Y
                             then Best.Rarity < L (Id (K)).Count)));
      end loop;
      return Best;
   end Pick;

   type Run is record
      First, Last, Shift : Natural;
   end record;

   function Expand (Text : Sequence; N : Count; X, Y : Positive) return Run
   with
     Pre  =>
       Fits (Text, N)
       and then X <= N
       and then Y in N + 1 .. Text'Last
       and then Text (X) = Text (Y),
     Post =>
       Expand'Result.First in 1 .. X
       and then Expand'Result.Last in X .. N
       and then Expand'Result.Shift = Y - X
       and then Expand'Result.First + Expand'Result.Shift > N
       and then Expand'Result.Last + Expand'Result.Shift <= Text'Last
       and then (for all K in Expand'Result.First .. Expand'Result.Last =>
                   Text (K) = Text (K + Expand'Result.Shift))
       and then (if Expand'Result.First > 1
                   and then Expand'Result.First + Expand'Result.Shift > N + 1
                 then
                   Text (Expand'Result.First - 1)
                   /= Text (Expand'Result.First - 1 + Expand'Result.Shift))
       and then (if Expand'Result.Last < N
                   and then Expand'Result.Last + Expand'Result.Shift
                            < Text'Last
                 then
                   Text (Expand'Result.Last + 1)
                   /= Text (Expand'Result.Last + 1 + Expand'Result.Shift))
   is
      S    : constant Positive := Y - X;
      F, L : Positive := X;
   begin
      while F > 1
        and then F + S > N + 1
        and then Text (F - 1) = Text (F - 1 + S)
      loop
         pragma Loop_Variant (Decreases => F);
         pragma Loop_Invariant (F in 1 .. X and then F + S > N);
         pragma
           Loop_Invariant (for all K in F .. X => Text (K) = Text (K + S));
         F := F - 1;
      end loop;
      while L < N
        and then L + S < Text'Last
        and then Text (L + 1) = Text (L + 1 + S)
      loop
         pragma Loop_Variant (Decreases => N - L);
         pragma Loop_Invariant (L in X .. N and then L + S <= Text'Last);
         pragma
           Loop_Invariant (for all K in F .. L => Text (K) = Text (K + S));
         L := L + 1;
      end loop;
      return (F, L, S);
   end Expand;

   function Span_Length
     (Text : Sequence; N : Count; X, Y : Positive) return Positive
   is (Expand (Text, N, X, Y).Last - Expand (Text, N, X, Y).First + 1);

   procedure Show_Seed
     (Text : Sequence; N : Count; List : Matches; K : Positive)
   with
     Ghost,
     Pre  =>
       Fits (Text, N)
       and then K in List'Range
       and then List (K).Y <= Text'Length - N
       and then Rare (Text, N, N + List (K).Y)
       and then (for all J in 1 .. N =>
                   (if Text (J) = Text (N + List (K).Y)
                    then
                      Span_Length (Text, N, J, N + List (K).Y)
                      <= List'Length)),
     Post => Histogram_Choice (Text, N, List)
   is
   begin
      null;
   end Show_Seed;

   function Run_Pairs (Text : Sequence; N : Count; R : Run) return Matches
   with
     Pre  =>
       Fits (Text, N)
       and then R.First in 1 .. R.Last
       and then R.Last <= N
       and then R.Shift <= Text'Last - R.Last
       and then R.First + R.Shift > N
       and then (for all I in R.First .. R.Last =>
                   Text (I) = Text (I + R.Shift)),
     Post =>
       Run_Pairs'Result'First = 1
       and then Run_Pairs'Result'Last = R.Last - R.First + 1
       and then Chain (Text, N, Run_Pairs'Result)
       and then (for all K in Run_Pairs'Result'Range =>
                   Run_Pairs'Result (K)
                   = (R.First + K - 1, R.First + K - 1 + R.Shift - N))
   is
      L : constant Matches (1 .. R.Last - R.First + 1) :=
        [for K in 1 .. R.Last - R.First + 1 =>
           (R.First + K - 1, R.First + K - 1 + R.Shift - N)];
   begin
      for K in L'Range loop
         pragma
           Assert
             (L (K).X in R.First .. R.Last
                and then N + L (K).Y = L (K).X + R.Shift);
         pragma Loop_Invariant (Chain (Text, N, L (1 .. K)));
      end loop;
      return L;
   end Run_Pairs;

   function Histogram_Run (Text : Sequence; N : Count) return Matches
   with
     Pre  => Fits (Text, N),
     Post =>
       Histogram_Run'Result'First = 1
       and then Histogram_Run'Result'Last = Histogram_Run'Result'Length
       and then Histogram_Run'Result'Length <= Natural'Min (N, Text'Length - N)
       and then Chain (Text, N, Histogram_Run'Result)
       and then Histogram_Choice (Text, N, Histogram_Run'Result)
       and then (for all K in 2 .. Histogram_Run'Result'Last =>
                   Histogram_Run'Result (K).X
                   = Histogram_Run'Result (K - 1).X + 1
                   and then Histogram_Run'Result (K).Y
                            = Histogram_Run'Result (K - 1).Y + 1)
   is
      Id : Numbers (Text'Range);
      L  : Entries (Text'Range);
      S  : Seed;
   begin
      Classes.Classify (Text, Id);
      Tally (Text, Id, 0, N, L);
      S := Pick (Text, N, Id, L);
      if S.Rarity > Max_Occurrences then
         pragma
           Assert
             (for all J in N + 1 .. Text'Last =>
                Frequency (Text, 0, N, Text (J)) not in 1 .. Max_Occurrences);
         return [];
      end if;
      declare
         Winner : Positive := S.X;
         Best   : Run := Expand (Text, N, S.X, S.Y);
      begin
         for I in 1 .. N loop
            pragma
              Loop_Invariant
                (Winner <= N
                   and then Text (Winner) = Text (S.Y)
                   and then Best = Expand (Text, N, Winner, S.Y));
            pragma
              Loop_Invariant
                (for all K in 1 .. I - 1 =>
                   (if Text (K) = Text (S.Y)
                    then
                      Span_Length (Text, N, K, S.Y)
                      <= Best.Last - Best.First + 1));
            if Text (I) = Text (S.Y) then
               declare
                  Candidate : constant Run := Expand (Text, N, I, S.Y);
               begin
                  if Candidate.Last - Candidate.First > Best.Last - Best.First
                  then
                     Winner := I;
                     Best := Candidate;
                  end if;
               end;
            end if;
         end loop;
         declare
            List : constant Matches := Run_Pairs (Text, N, Best);
         begin
            pragma Assert (N + List (Winner - Best.First + 1).Y = S.Y);
            Show_Seed (Text, N, List, Winner - Best.First + 1);
            return List;
         end;
      end;
   end Histogram_Run;

   procedure Chain_Bounds (Text : Sequence; N : Count; List : Matches)
   with
     Ghost,
     Pre  => Fits (Text, N) and then Chain (Text, N, List),
     Post => List'Length <= Natural'Min (N, Text'Length - N)
   is
   begin
      for I in List'Range loop
         pragma
           Loop_Invariant
             (List (I).X >= I - List'First + 1
                and then List (I).Y >= I - List'First + 1);
      end loop;
   end Chain_Bounds;

   type Selection (Capacity : Count) is record
      List   : Matches (1 .. Capacity);
      Levels : Numbers (1 .. Capacity);
      Last   : Natural;
   end record;
   function Selected (Text : Sequence; N : Count) return Selection
   with
     Pre  => Fits (Text, N),
     Post =>
       Selected'Result.Capacity = N
       and then Selected'Result.Last <= N
       and then Chain
                  (Text, N, Selected'Result.List (1 .. Selected'Result.Last))
       and then (for all K in 1 .. Selected'Result.Last =>
                   Unique_Pair (Text, N, Selected'Result.List (K)))
       and then (for all X in 1 .. N =>
                   (for all Y in 1 .. Text'Length - N =>
                      (if Unique_Pair (Text, N, (X, Y))
                       then
                         Selected'Result.Levels (X)
                         in 1 .. Selected'Result.Last
                         and then (for all U in 1 .. X - 1 =>
                                     (for all V in 1 .. Y - 1 =>
                                        (if Unique_Pair (Text, N, (U, V))
                                         then
                                           Selected'Result.Levels (U)
                                           < Selected'Result.Levels (X)))))))
   is
   begin
      return S : Selection (N) do
         Select_Unique (Text, N, S.List, S.Last, S.Levels);
      end return;
   end Selected;

   function Patience_Length (Text : Sequence; N : Count) return Natural
   is (Selected (Text, N).Last);

   function Plan (Text : Sequence; N : Count; Method : Style) return Matches is
   begin
      if Method = Histogram then
         return Histogram_Run (Text, N);
      end if;
      declare
         S : constant Selection := Selected (Text, N);
      begin
         Chain_Bounds (Text, N, S.List (1 .. S.Last));
         return S.List (1 .. S.Last);
      end;
   end Plan;

   procedure Lemma_Patience (Text : Sequence; N : Count; Alternative : Matches)
   is
      S : constant Selection := Selected (Text, N);
   begin
      for K in Alternative'Range loop
         pragma
           Loop_Invariant
             (S.Levels (Alternative (K).X) >= K - Alternative'First + 1);
      end loop;
   end Lemma_Patience;
end Sequence_Diffs.Anchors;
