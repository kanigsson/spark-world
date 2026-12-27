with Ada.Unchecked_Deallocation;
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
         pragma
           Assert
             (for all Y in 1 .. Text'Length - N =>
                (if Unique_Pair (Text, N, (I, Y))
                 then L (Id (I)).Count = 1 and then R (Id (I)).Count = 1));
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

   procedure Append_Unique
     (Text : Sequence; N : Count; List : in out Matches; P : Matched_Pair)
   with
     Pre  =>
       Fits (Text, N)
       and then List'First = 1
       and then List'Last in 1 .. N
       and then Chain (Text, N, List (1 .. List'Last - 1))
       and then (for all J in 1 .. List'Last - 1 =>
                   Unique_Pair (Text, N, List (J)))
       and then Unique_Pair (Text, N, P)
       and then (if List'Last > 1
                 then
                   List (List'Last - 1).X < P.X
                   and then List (List'Last - 1).Y < P.Y),
     Post =>
       Chain (Text, N, List)
       and then List (List'Last) = P
       and then (for all J in List'Range => Unique_Pair (Text, N, List (J)))
   is
   begin
      List (List'Last) := P;
   end Append_Unique;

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
      type Numbers_Ref is access Numbers;
      type Entries_Ref is access Entries;
      procedure Free is new Ada.Unchecked_Deallocation (Numbers, Numbers_Ref);
      procedure Free is new Ada.Unchecked_Deallocation (Entries, Entries_Ref);
      Id                               : Numbers_Ref :=
        new Numbers'(Text'Range => 0);
      L, R                             : Entries_Ref :=
        new Entries'(Text'Range => (0, 0));
      Rows, Cols, Number, Chosen, Pile : Numbers_Ref :=
        new Numbers'(1 .. N => 0);
      Used                             : Natural;
   begin
      Classes.Classify (Text, Id.all);
      Tally (Text, Id.all, 0, N, L.all);
      Tally (Text, Id.all, N, Text'Last, R.all);
      Candidates
        (Text, N, Id.all, L.all, R.all, Rows.all, Cols.all, Number.all, Used);
      Free (L);
      Free (R);
      Free (Id);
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
         Append_Unique
           (Text, N, List (1 .. K), (Rows (Chosen (K)), Cols (Chosen (K))));
         pragma
           Loop_Invariant (List (K) = (Rows (Chosen (K)), Cols (Chosen (K))));
         pragma Loop_Invariant (Chain (Text, N, List (1 .. K)));
         pragma
           Loop_Invariant
             (for all J in 1 .. K => Unique_Pair (Text, N, List (J)));
      end loop;
      Free (Rows);
      Free (Cols);
      Free (Number);
      Free (Chosen);
      Free (Pile);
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

   function Last_Occurrence
     (Id : Numbers; Class_Id : Positive; Stop, Last : Natural) return Boolean
   is (Last <= Stop
       and then (Last = 0 or else Id (Last) = Class_Id)
       and then (for all K in Last + 1 .. Stop => Id (K) /= Class_Id))
   with
     Ghost,
     Pre => Id'First = 1 and then Stop <= Id'Last and then Stop <= Max_Length;

   procedure Link_Occurrences
     (Id : Numbers; N : Count; Heads, Previous : out Numbers)
   with
     Pre  =>
       Id'First = 1
       and then N <= Id'Last
       and then Heads'First = 1
       and then Heads'Last = Id'Last
       and then Previous'First = 1
       and then Previous'Last = N
       and then (for all I in Id'Range => Id (I) in 1 .. I),
     Post =>
       (for all C in Heads'Range => Last_Occurrence (Id, C, N, Heads (C)))
       and then (for all I in Previous'Range =>
                   Last_Occurrence (Id, Id (I), I - 1, Previous (I)))
   is
   begin
      Heads := [others => 0];
      Previous := [others => 0];
      for I in 1 .. N loop
         Previous (I) := Heads (Id (I));
         Heads (Id (I)) := I;
         pragma
           Loop_Invariant
             (for all C in Heads'Range =>
                Last_Occurrence (Id, C, I, Heads (C)));
         pragma
           Loop_Invariant
             (for all K in 1 .. I =>
                Last_Occurrence (Id, Id (K), K - 1, Previous (K)));
      end loop;
   end Link_Occurrences;

   type Run is record
      First, Last, Shift : Natural;
   end record;

   function Length (R : Run) return Positive
   is (R.Last - R.First + 1)
   with Pre => R.First in 1 .. R.Last;

   function Run_Bounds (Text : Sequence; N : Count; R : Run) return Boolean
   is (R.First in 1 .. R.Last
       and then R.Last <= N
       and then R.Shift <= Text'Last - R.Last
       and then R.First + R.Shift > N)
   with Ghost, Pre => Fits (Text, N);

   function Maximal_Run (Text : Sequence; N : Count; R : Run) return Boolean
   is ((for all K in R.First .. R.Last => Text (K) = Text (K + R.Shift))
       and then (if R.First > 1 and then R.First + R.Shift > N + 1
                 then Text (R.First - 1) /= Text (R.First - 1 + R.Shift))
       and then (if R.Last < N and then R.Last + R.Shift < Text'Last
                 then Text (R.Last + 1) /= Text (R.Last + 1 + R.Shift)))
   with
     Ghost,
     Pre      => Fits (Text, N) and then Run_Bounds (Text, N, R),
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   function Expand (Text : Sequence; N : Count; X, Y : Positive) return Run
   with
     Pre  =>
       Fits (Text, N)
       and then X <= N
       and then Y in N + 1 .. Text'Last
       and then Text (X) = Text (Y),
     Post =>
       Run_Bounds (Text, N, Expand'Result)
       and then Maximal_Run (Text, N, Expand'Result)
       and then X in Expand'Result.First .. Expand'Result.Last
       and then Expand'Result.Shift = Y - X
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Maximal_Run);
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
   is (Length (Expand (Text, N, X, Y)));

   procedure Same_Run (Text : Sequence; N : Count; A, B : Run; X : Positive)
   with
     Ghost,
     Pre  =>
       Fits (Text, N)
       and then Run_Bounds (Text, N, A)
       and then Run_Bounds (Text, N, B)
       and then Maximal_Run (Text, N, A)
       and then Maximal_Run (Text, N, B)
       and then A.Shift = B.Shift
       and then X in A.First .. A.Last
       and then X in B.First .. B.Last,
     Post => A = B
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Maximal_Run);
   begin
      if A.First < B.First then
         pragma Assert (B.First - 1 in A.First .. A.Last);
         pragma Assert (B.First + B.Shift > N + 1);
         pragma Assert (Text (B.First - 1) = Text (B.First - 1 + B.Shift));
      elsif B.First < A.First then
         pragma Assert (A.First - 1 in B.First .. B.Last);
         pragma Assert (A.First + A.Shift > N + 1);
         pragma Assert (Text (A.First - 1) = Text (A.First - 1 + A.Shift));
      end if;
      if A.Last < B.Last then
         pragma Assert (A.Last + 1 in B.First .. B.Last);
         pragma Assert (A.Last + A.Shift < Text'Last);
         pragma Assert (Text (A.Last + 1) = Text (A.Last + 1 + A.Shift));
      elsif B.Last < A.Last then
         pragma Assert (B.Last + 1 in A.First .. A.Last);
         pragma Assert (B.Last + B.Shift < Text'Last);
         pragma Assert (Text (B.Last + 1) = Text (B.Last + 1 + B.Shift));
      end if;
   end Same_Run;

   --  One maximal run per alignment diagonal, indexed by Y - X.
   type Runs is array (Positive range <>) of Run;

   function Valid_Cache
     (Text : Sequence; N : Count; Cache : Runs) return Boolean
   is (for all D in Cache'Range =>
         (if Cache (D).Last /= 0
          then
            Cache (D).Shift = D
            and then Run_Bounds (Text, N, Cache (D))
            and then Maximal_Run (Text, N, Cache (D))))
   with
     Ghost,
     Pre      => Fits (Text, N),
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Reset_Cache (Text : Sequence; N : Count; Cache : out Runs)
   with Pre => Fits (Text, N), Post => Valid_Cache (Text, N, Cache)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Valid_Cache);
   begin
      Cache := [others => (0, 0, 0)];
   end Reset_Cache;

   procedure Candidate_Run
     (Text  : Sequence;
      N     : Count;
      X, Y  : Positive;
      Cache : in out Runs;
      R     : out Run)
   with
     Pre  =>
       Fits (Text, N)
       and then X <= N
       and then Y in N + 1 .. Text'Last
       and then Text (X) = Text (Y)
       and then Cache'First = 1
       and then Cache'Last = Text'Last
       and then Valid_Cache (Text, N, Cache),
     Post =>
       Valid_Cache (Text, N, Cache)
       and then Run_Bounds (Text, N, R)
       and then Maximal_Run (Text, N, R)
       and then X in R.First .. R.Last
       and then R.Shift = Y - X
       and then Length (R) = Span_Length (Text, N, X, Y)
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Valid_Cache);
      D : constant Positive := Y - X;
   begin
      if X in Cache (D).First .. Cache (D).Last then
         R := Cache (D);
         Same_Run (Text, N, R, Expand (Text, N, X, Y), X);
      else
         R := Expand (Text, N, X, Y);
         Cache (D) := R;
      end if;
   end Candidate_Run;

   function Column_Bounded
     (Text : Sequence; N : Count; Y : Positive; After, Bound : Natural)
      return Boolean
   is (for all I in After + 1 .. N =>
         (if Text (I) = Text (Y) then Span_Length (Text, N, I, Y) <= Bound))
   with
     Ghost,
     Pre =>
       Fits (Text, N) and then Y in N + 1 .. Text'Last and then After <= N;

   procedure Show_Seed
     (Text : Sequence; N : Count; List : Matches; K : Positive)
   with
     Ghost,
     Pre  =>
       Fits (Text, N)
       and then K in List'Range
       and then List (K).Y <= Text'Length - N
       and then Rare (Text, N, N + List (K).Y)
       and then (for all J in N + 1 .. Text'Last =>
                   (if Rare (Text, N, J)
                    then Column_Bounded (Text, N, J, 0, List'Length))),
     Post => Histogram_Choice (Text, N, List)
   is
   begin
      null;
   end Show_Seed;

   function Run_Pairs (Text : Sequence; N : Count; R : Run) return Matches
   with
     Pre  =>
       Fits (Text, N)
       and then Run_Bounds (Text, N, R)
       and then Maximal_Run (Text, N, R),
     Post =>
       Run_Pairs'Result'First = 1
       and then Run_Pairs'Result'Last = R.Last - R.First + 1
       and then Chain (Text, N, Run_Pairs'Result)
       and then (for all K in Run_Pairs'Result'Range =>
                   Run_Pairs'Result (K)
                   = (R.First + K - 1, R.First + K - 1 + R.Shift - N))
   is
      pragma
        Annotate
          (GNATprove, Unhide_Info, "Expression_Function_Body", Maximal_Run);
   begin
      return
         L : constant Matches (1 .. R.Last - R.First + 1) :=
           [for K in 1 .. R.Last - R.First + 1 =>
              (R.First + K - 1, R.First + K - 1 + R.Shift - N)]
      do
         for K in L'Range loop
            pragma
              Assert
                (L (K).X in R.First .. R.Last
                   and then N + L (K).Y = L (K).X + R.Shift);
            pragma Loop_Invariant (Chain (Text, N, L (1 .. K)));
         end loop;
      end return;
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
      type Numbers_Ref is access Numbers;
      type Entries_Ref is access Entries;
      procedure Free is new Ada.Unchecked_Deallocation (Numbers, Numbers_Ref);
      procedure Free is new Ada.Unchecked_Deallocation (Entries, Entries_Ref);
      Id, Heads : Numbers_Ref := new Numbers'(Text'Range => 0);
      Previous  : Numbers_Ref := new Numbers'(1 .. N => 0);
      L         : Entries_Ref := new Entries'(Text'Range => (0, 0));
      S         : Seed;

      procedure Best_Through
        (Id, Heads, Previous : Numbers;
         Y                   : Positive;
         Cache               : in out Runs;
         Winner              : out Positive;
         Best                : out Run)
      with
        Pre  =>
          Fits (Text, N)
          and then Heads'First = 1
          and then Heads'Last = Text'Last
          and then Previous'First = 1
          and then Previous'Last = N
          and then Classes.Equivalent (Text, Id)
          and then Y in N + 1 .. Text'Last
          and then Heads (Id (Y)) > 0
          and then Last_Occurrence (Id, Id (Y), N, Heads (Id (Y)))
          and then (for all I in Previous'Range =>
                      Last_Occurrence (Id, Id (I), I - 1, Previous (I)))
          and then Cache'First = 1
          and then Cache'Last = Text'Last
          and then Valid_Cache (Text, N, Cache),
        Post =>
          Valid_Cache (Text, N, Cache)
          and then Run_Bounds (Text, N, Best)
          and then Maximal_Run (Text, N, Best)
          and then Winner in Best.First .. Best.Last
          and then Best.Shift = Y - Winner
          and then Column_Bounded (Text, N, Y, 0, Length (Best))
      is
         Head : constant Positive := Heads (Id (Y));
         I    : Natural := Head;
      begin
         Winner := I;
         Candidate_Run (Text, N, I, Y, Cache, Best);
         while I > 0 loop
            pragma Loop_Variant (Decreases => I);
            pragma Loop_Invariant (I <= N);
            pragma Loop_Invariant (Id (I) = Id (Y));
            pragma Loop_Invariant (Valid_Cache (Text, N, Cache));
            pragma
              Loop_Invariant
                (Run_Bounds (Text, N, Best)
                   and then Maximal_Run (Text, N, Best)
                   and then Winner in Best.First .. Best.Last
                   and then Best.Shift = Y - Winner);
            pragma
              Loop_Invariant (Column_Bounded (Text, N, Y, I, Length (Best)));
            declare
               R : Run;
            begin
               Candidate_Run (Text, N, I, Y, Cache, R);
               --  The last occurrence wins a tie. Otherwise, keep walking
               --  backward to the first occurrence of a maximum-length run.
               if Length (R) > Length (Best)
                 or else (Length (R) = Length (Best) and then Winner /= Head)
               then
                  Best := R;
                  Winner := I;
               end if;
               pragma
                 Assert (Column_Bounded (Text, N, Y, I - 1, Length (Best)));
            end;
            I := Previous (I);
         end loop;
      end Best_Through;
   begin
      Classes.Classify (Text, Id.all);
      Tally (Text, Id.all, 0, N, L.all);
      S := Pick (Text, N, Id.all, L.all);
      if S.Rarity > Max_Occurrences then
         pragma
           Assert
             (for all J in N + 1 .. Text'Last =>
                Frequency (Text, 0, N, Text (J)) not in 1 .. Max_Occurrences);
         Free (L);
         Free (Id);
         Free (Heads);
         Free (Previous);
         return [];
      end if;
      Link_Occurrences (Id.all, N, Heads.all, Previous.all);
      declare
         type Runs_Ref is access Runs;
         procedure Free is new Ada.Unchecked_Deallocation (Runs, Runs_Ref);
         Cache : Runs_Ref := new Runs'(Text'Range => (0, 0, 0));
         X     : Positive := S.X;
         Y     : Positive := S.Y;
         Best  : Run;
      begin
         Reset_Cache (Text, N, Cache.all);
         Candidate_Run (Text, N, X, Y, Cache.all, Best);
         for J in N + 1 .. Text'Last loop
            pragma Loop_Invariant (Valid_Cache (Text, N, Cache.all));
            pragma
              Loop_Invariant
                (Run_Bounds (Text, N, Best)
                   and then Maximal_Run (Text, N, Best)
                   and then X in Best.First .. Best.Last
                   and then Rare (Text, N, Y)
                   and then Best.Shift = Y - X);
            pragma
              Loop_Invariant
                (for all K in N + 1 .. J - 1 =>
                   (if Rare (Text, N, K)
                    then Column_Bounded (Text, N, K, 0, Length (Best))));
            if L (Id (J)).Count = S.Rarity then
               declare
                  I : Positive;
                  R : Run;
               begin
                  pragma Assert (Id (L (Id (J)).Last) = Id (J));
                  Best_Through
                    (Id.all, Heads.all, Previous.all, J, Cache.all, I, R);
                  if Length (R) > Length (Best) then
                     Best := R;
                     X := I;
                     Y := J;
                  end if;
               end;
            end if;
         end loop;
         declare
            List : constant Matches := Run_Pairs (Text, N, Best);
         begin
            pragma Assert (N + List (X - Best.First + 1).Y = Y);
            Show_Seed (Text, N, List, X - Best.First + 1);
            Free (Cache);
            Free (L);
            Free (Id);
            Free (Heads);
            Free (Previous);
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
