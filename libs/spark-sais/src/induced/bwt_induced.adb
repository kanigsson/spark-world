with BWT_Induced.Marked;
with BWT_Induced.Expansion;
with BWT_Induced.Byte_Expansion;
with BWT_Induced.Number_Expansion;
with BWT_Induced.Spans;
with BWT_Induced.Path_Lengths;
with BWT_Induced.Restoration;
with BWT_Induced.Byte_Restoration;
with BWT_Induced.Number_Restoration;
with BWT_Induced.Keys;
with BWT_Induced.Byte_Keys;
with BWT_Induced.Number_Keys;
with BWT_Induced.Packing;
with BWT_Induced.Naming;
with BWT_Induced.Byte_Naming;
with BWT_Induced.Number_Naming;
with BWT_Induced.Sorted_Seeding;
with BWT_Induced.Byte_Seeding;
with BWT_Induced.Number_Seeding;
with BWT_Induced.Placement;
with BWT_Induced.Byte_Placement;
with BWT_Induced.Number_Placement;
with BWT_Induced.Cycles;
with BWT_Induced.Byte_Cycles;
with BWT_Induced.Number_Cycles;
with BWT_Induced.Byte_Cycle_Proofs;
with BWT_Induced.Factors;
with BWT_Induced.Emission;
with BWT_Induced.Positions;
with BWT.Bijective;

--  Circular SA-IS, following Bannai, Karkkainen, Koppl and Piatkowski,
--  https://arxiv.org/abs/1911.06985. Adapted from Marcin Piatkowski's
--  MIT-licensed bbwt implementation (revision 4f7af763); see LICENSE.bbwt.

package body BWT_Induced
  with SPARK_Mode
is
   type Flags is array (Positive range <>) of Boolean with Pack;

   procedure Sort_Integers
     (Text : Numbers; Ends : Numbers; Alphabet : Positive; SA : out Numbers)
   with
     Pre                =>
       Text'First = 1
       and then Text'Length <= BWT.Max_Length
       and then Factors.Shape (Ends)
       and then Ends'Length = Text'Length
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then Alphabet <= BWT.Max_Length
       and then (for all C of Text => C < Alphabet)
       and then Number_Cycles.Factorization (Text, Factors.Rows_Of (Ends)),
     Post               =>
       Number_Cycles.Ordered (Text, Factors.Rows_Of (Ends), SA),
     Subprogram_Variant => (Decreases => Text'Length, Decreases => 2);

   --  Ends is zero except at factor starts, where it gives the last index.
   --  Recursive factors are inherited from the original factorization;
   --  they must not be refactorized after naming LMS substrings.
   generic
      type Symbol is (<>);
      type Symbols is array (Positive range <>) of Symbol;
      with package Model is new BWT_Induced.Cycles (Symbol, Symbols)with Ghost;
      with package Expanding is new
        BWT_Induced.Expansion (Symbol, Symbols, Model)with Ghost;
      with package Namer is new BWT_Induced.Naming (Symbol, Symbols);
      with package Keys is new
        BWT_Induced.Keys (Symbol, Symbols, Model, Namer);
      with package Restore is new
        BWT_Induced.Restoration (Symbol, Symbols, Model);
      with package Placing is new
        BWT_Induced.Placement (Symbol, Symbols, Model)with Ghost;
      with package Seeding is new
        BWT_Induced.Sorted_Seeding (Symbol, Symbols, Model, Placing);
   procedure Sort
     (Text : Symbols; Ends : Numbers; Alphabet : Positive; SA : out Numbers)
   with
     Pre                =>
       Text'First = 1
       and then Text'Length <= BWT.Max_Length
       and then Factors.Shape (Ends)
       and then Ends'Length = Text'Length
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then Alphabet <= BWT.Max_Length
       and then (for all C of Text => Symbol'Pos (C) in 0 .. Alphabet - 1)
       and then Model.Factorization (Text, Factors.Rows_Of (Ends)),
     Post               => Model.Ordered (Text, Factors.Rows_Of (Ends), SA),
     Subprogram_Variant => (Decreases => Text'Length, Decreases => 1);

   procedure Sort
     (Text : Symbols; Ends : Numbers; Alphabet : Positive; SA : out Numbers)
   is
      N          : constant Natural := Text'Length;
      One_Factor : constant Boolean := N > 0 and then Ends (1) = N;
      Rows       : constant BWT.Table := Factors.Rows_Of (Ends)
      with Ghost;
      Starts     : Flags (1 .. N) := (others => False);
      S_Type     : Flags (1 .. N) := (others => False);
      Special    : Flags (1 .. N) := (others => False);
      Bounds     : Numbers (1 .. Alphabet + 1) := (others => 0);
      Cursor     : Numbers (1 .. Alphabet + 1);
      Names      : Numbers (1 .. N) := (others => 0);
      Lengths    : Numbers (1 .. N)
      with Ghost;
      Seen, Loc  : Numbers (1 .. N) := (others => 0)
      with Ghost;
      M          : Natural := 0;
      Labels     : Natural := 0;

      function LMS (P : Positive) return Boolean
      is (Starts (P)
          or else (P > 1 and then S_Type (P) and then not S_Type (P - 1)))
      with Pre => P in 1 .. N;

      function Exact_Span
        (Lengths : Numbers; P, Last : Positive) return Boolean
      renames Spans.Exact;

      procedure Classify
      with
        Inline,
        Pre  =>
          Text'First = 1
          and then N <= BWT.Max_Length
          and then Factors.Shape (Ends)
          and then Ends'Length = N
          and then Model.Factorization (Text, Rows)
          and then (for all P in 1 .. N =>
                      not Starts (P)
                      and then not S_Type (P)
                      and then not Special (P)
                      and then Names (P) = 0),
        Post =>
          (for all P in 1 .. N =>
             Starts (P) = (Ends (P) /= 0)
             and then S_Type (P)
                      = Model.LE
                          (Text,
                           Rows (P),
                           Model.Next_Rotation (Rows (P)),
                           2 * N)
             and then (if Names (P) > 0
                       then Exact_Span (Names, P, Ends (Rows (P).First)))
             and then Names (P) <= N - P + 1
             and then (if Names (P) > 0 then P < N and then Names (P + 1) = 0)
             and then ((Names (P) > 0) = (LMS (P) and then not Special (P))))
          and then (for all P in 1 .. N => Special (P) = (Ends (P) = P))
          and then (for all P in 1 .. N => (if Special (P) then Starts (P)))
          and then (for all P in 1 .. N => (if Starts (P) then S_Type (P)))
          and then (for all P in 1 .. N =>
                      (if not Special (P)
                       then
                         not Model.Equal_Prefix
                               (Text,
                                Rows (P),
                                Model.Next_Rotation (Rows (P)),
                                2 * N)));

      procedure Classify is
         use type BWT.Rotation;
      begin
         --  Classify within each cycle; the last position is L unless the
         --  cycle is a singleton. The first position is always an LMS seed.
         declare
            First : Positive := 1;
         begin
            Spans.Empty_Prefix (Names, Ends, Rows);
            while First <= N loop
               pragma Loop_Invariant (First <= N + 1);
               pragma
                 Loop_Invariant (Spans.Prefix_Done (Names, Ends, Rows, First));
               pragma Loop_Invariant (if First <= N then Ends (First) > 0);
               pragma
                 Loop_Invariant
                   (for all P in 1 .. First - 1 =>
                      Starts (P) = (Ends (P) /= 0));
               pragma
                 Loop_Invariant
                   (for all P in First .. N =>
                      not Starts (P)
                      and then not S_Type (P)
                      and then not Special (P)
                      and then Names (P) = 0);
               pragma
                 Loop_Invariant
                   (for all P in 1 .. First - 1 => Names (P) <= N - P + 1);
               pragma
                 Loop_Invariant
                   (for all P in 1 .. First - 1 =>
                      (Names (P) > 0) = (LMS (P) and then not Special (P)));
               pragma
                 Loop_Invariant
                   (for all P in 1 .. First - 1 =>
                      (if Special (P) then Starts (P)));
               pragma
                 Loop_Invariant
                   (for all P in 1 .. First - 1 =>
                      (if Starts (P) then S_Type (P)));
               pragma
                 Loop_Invariant
                   (for all P in 1 .. First - 1 =>
                      (if Names (P) > 0
                       then P < First - 1 and then Names (P + 1) = 0));
               pragma
                 Loop_Invariant
                   (for all P in 1 .. First - 1 =>
                      S_Type (P)
                      = Model.LE
                          (Text,
                           Rows (P),
                           Model.Next_Rotation (Rows (P)),
                           2 * N));
               pragma
                 Loop_Invariant
                   (for all P in 1 .. First - 1 =>
                      Special (P) = (Ends (P) = P));
               pragma Loop_Variant (Increases => First);
               declare
                  Last            : constant Positive := Ends (First);
                  Earlier         : constant Numbers := Names
                  with Ghost;
                  Previous        : Numbers (1 .. N)
                  with Ghost;
                  Constant_Factor : Boolean := True;
                  Next            : Positive := Last + 1;
               begin
                  pragma Assert (Rows (First) = (First, Last - First + 1, 0));
                  if First < Last then
                     pragma
                       Assert
                         (Model.Next_Rotation (Rows (First))
                            = Rows (First + 1));
                     Model.Order_Laws
                       (Text, Rows (First), Rows (First + 1), 2 * N);
                     pragma
                       Assert
                         (Model.Next_Rotation (Rows (Last)) = Rows (First));
                  else
                     Model.Order_Laws
                       (Text, Rows (First), Rows (First), 2 * N);
                  end if;
                  pragma
                    Assert
                      (Model.LE
                         (Text,
                          Rows (First),
                          Model.Next_Rotation (Rows (First)),
                          2 * N));
                  Starts (First) := True;
                  S_Type (First) := True;
                  pragma
                    Assert
                      (S_Type (Last)
                         = Model.LE
                             (Text,
                              Rows (Last),
                              Model.Next_Rotation (Rows (Last)),
                              2 * N));
                  for P in reverse First .. Last - 1 loop
                     pragma
                       Assert (Model.Next_Rotation (Rows (P)) = Rows (P + 1));
                     pragma
                       Assert
                         (S_Type (P + 1)
                            = Model.LE
                                (Text,
                                 Rows (P + 1),
                                 Model.Next_Rotation (Rows (P + 1)),
                                 2 * N));
                     Model.Adjacent_Order (Text, Rows (P));
                     Model.Letter_Zero (Text, Rows (P));
                     Model.Letter_Zero (Text, Rows (P + 1));
                     pragma
                       Assert
                         ((Text (P) < Text (P + 1)
                           or else (Text (P) = Text (P + 1)
                                    and then S_Type (P + 1)))
                            = Model.LE
                                (Text,
                                 Rows (P),
                                 Model.Next_Rotation (Rows (P)),
                                 2 * N));
                     if Text (P) < Text (P + 1)
                       or else (Text (P) = Text (P + 1)
                                and then S_Type (P + 1))
                     then
                        S_Type (P) := True;
                     end if;
                     pragma
                       Assert
                         (S_Type (P)
                            = Model.LE
                                (Text,
                                 Rows (P),
                                 Model.Next_Rotation (Rows (P)),
                                 2 * N));
                     Constant_Factor :=
                       Constant_Factor and then Text (P) = Text (Last);
                     pragma
                       Assert
                         (if P = First and then Constant_Factor
                            then not S_Type (P + 1));
                     pragma Assert (if P = First then not Constant_Factor);
                     pragma
                       Loop_Invariant (if P = First then not Constant_Factor);
                     pragma Loop_Invariant (S_Type (First));
                     pragma
                       Loop_Invariant
                         (for all Q in First + 1 .. P - 1 => not S_Type (Q));
                     pragma
                       Loop_Invariant
                         (for all Q in P .. Last =>
                            S_Type (Q)
                            = Model.LE
                                (Text,
                                 Rows (Q),
                                 Model.Next_Rotation (Rows (Q)),
                                 2 * N));
                     pragma
                       Loop_Invariant (if First < Last then not S_Type (Last));
                     pragma
                       Loop_Invariant
                         (if Constant_Factor
                            then
                              (for all Q in P .. Last =>
                                 Text (Q) = Text (Last)
                                 and then S_Type (Q) = (Q = First)));
                  end loop;
                  Special (First) := Constant_Factor;
                  if not Constant_Factor then
                     pragma Assert (First < Last);
                     pragma Assert (not S_Type (Last));
                     Spans.Empty_Factor (Names, Last);
                     for P in reverse First .. Last loop
                        declare
                           Boundary : constant Positive := Next
                           with Ghost;
                        begin
                           Previous := Names;
                           if LMS (P) then
                              Names (P) := Next - P;
                              Next := P;
                           end if;
                           Spans.Extend (Previous, Names, P, Boundary, Last);
                        end;
                        pragma Loop_Invariant (Next in P .. Last + 1);
                        pragma
                          Loop_Invariant
                            (if Next <= Last then Names (Next) > 0);
                        pragma
                          Loop_Invariant
                            (for all J in P .. Next - 1 => Names (J) = 0);
                        pragma
                          Loop_Invariant (Spans.Factor_Done (Names, P, Last));
                        pragma
                          Loop_Invariant
                            (for all Q in P .. Last =>
                               (if Names (Q) > 0
                                then Q < Last and then Names (Q + 1) = 0));
                        pragma
                          Loop_Invariant
                            (for all Q in First .. P - 1 => Names (Q) = 0);
                        pragma
                          Loop_Invariant
                            (for all Q in P .. Last =>
                               Names (Q) <= N - Q + 1
                               and then ((Names (Q) > 0) = LMS (Q)));
                     end loop;
                  end if;
                  Spans.Append_Factor
                    (Earlier, Names, Ends, Rows, First, Last);
                  First := Last + 1;
               end;
            end loop;
         end;
         Spans.Finish_Prefix (Names, Ends, Rows);
         for P in 1 .. N loop
            if not Special (P) then
               pragma Assert (Rows (P).Length > 1);
               Model.Strict_Type (Text, Rows, P);
            end if;
            pragma
              Loop_Invariant
                (for all Q in 1 .. P =>
                   (if not Special (Q)
                    then
                      not Model.Equal_Prefix
                            (Text,
                             Rows (Q),
                             Model.Next_Rotation (Rows (Q)),
                             2 * N)));
         end loop;
      end Classify;

      procedure Count_Buckets
      with
        Inline,
        Pre  =>
          Text'First = 1
          and then N <= BWT.Max_Length
          and then Alphabet <= BWT.Max_Length
          and then (for all C of Text => Symbol'Pos (C) in 0 .. Alphabet - 1)
          and then (for all C of Bounds => C = 0),
        Post =>
          (for all C in Bounds'Range =>
             Bounds (C) = 1 + Model.Count_Less (Text, C - 1, N))
          and then Bounds (1) = 1
          and then Bounds (Alphabet + 1) = N + 1;

      procedure Count_Buckets is
      begin
         for P in Text'Range loop
            Bounds (Symbol'Pos (Text (P)) + 2) :=
              Bounds (Symbol'Pos (Text (P)) + 2) + 1;
            pragma Loop_Invariant (Bounds (1) = 0);
            pragma
              Loop_Invariant
                (for all C in 2 .. Alphabet + 1 =>
                   Bounds (C) = Model.Count_Equal (Text, C - 2, P));
         end loop;
         Model.Count_Alphabet (Text, Alphabet, N);
         Bounds (1) := 1;
         for C in 2 .. Alphabet + 1 loop
            Model.Count_Successor (Text, C - 2, N);
            Bounds (C) := Bounds (C) + Bounds (C - 1);
            pragma
              Loop_Invariant
                (for all D in 1 .. C =>
                   Bounds (D) = 1 + Model.Count_Less (Text, D - 1, N));
            pragma
              Loop_Invariant
                (for all D in C + 1 .. Alphabet + 1 =>
                   Bounds (D) = Model.Count_Equal (Text, D - 2, N));
         end loop;
      end Count_Buckets;

      procedure Seed_Unsorted
      with
        Inline,
        Pre  =>
          Model.Seed_Input (Text, Names)
          and then Alphabet <= BWT.Max_Length
          and then (for all C of Text => Symbol'Pos (C) in 0 .. Alphabet - 1)
          and then SA'First = 1
          and then SA'Length = N
          and then (for all C in Bounds'Range =>
                      Bounds (C) = 1 + Model.Count_Less (Text, C - 1, N)),
        Post =>
          Partial_Permutation (SA)
          and then (for all I in SA'Range =>
                      SA (I) in 0 .. N
                      and then (if SA (I) > 0
                                then
                                  Names (SA (I)) > 0
                                  and then I
                                           = Model.Seed_Slot
                                               (Text, Names, SA (I))))
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0
                       then SA (Model.Seed_Slot (Text, Names, P)) = P))
          and then Placing.Seeded (Text, Names, Bounds, SA);

      procedure Seed_Unsorted is
      begin
         SA := (others => 0);
         Cursor := Bounds;
         for P in 1 .. N loop
            if Names (P) /= 0 then
               declare
                  C    : constant Natural := Symbol'Pos (Text (P));
                  Slot : constant Positive := Model.Seed_Slot (Text, Names, P)
                  with Ghost;
               begin
                  Model.Seed_Distinct_Prefix (Text, Names, P);
                  pragma Assert (Cursor (C + 2) = Slot + 1);
                  pragma Assert (SA (Slot) = 0);
                  Cursor (C + 2) := Cursor (C + 2) - 1;
                  SA (Cursor (C + 2)) := P;
               end;
            end if;
            pragma
              Loop_Invariant
                (for all C in Cursor'Range => Cursor (C) in 1 .. N + 1);
            pragma Loop_Invariant (Cursor (1) = Bounds (1));
            pragma
              Loop_Invariant
                (for all C in 2 .. Alphabet + 1 =>
                   Cursor (C) + Model.Count_Marked (Text, Names, C - 2, P)
                   = Bounds (C));
            pragma
              Loop_Invariant
                (for all I in SA'Range =>
                   SA (I) in 0 .. P
                   and then (if SA (I) > 0
                             then
                               Names (SA (I)) > 0
                               and then I
                                        = Model.Seed_Slot
                                            (Text, Names, SA (I))));
            pragma
              Loop_Invariant
                (for all Q in 1 .. P =>
                   (if Names (Q) > 0
                    then SA (Model.Seed_Slot (Text, Names, Q)) = Q));
         end loop;
         Placing.Original_Seeds (Text, Names, Bounds, SA);
      end Seed_Unsorted;

      function LMS_Order (A, Lengths : Numbers) return Boolean
      is (for all I in A'Range =>
            (for all J in I .. A'Last =>
               (if A (I) in 1 .. N
                  and then A (J) in 1 .. N
                  and then Lengths (A (I)) > 0
                  and then Lengths (A (J)) > 0
                then
                  Keys.Key_LE
                    (Text,
                     Rows (A (I)),
                     Rows (A (J)),
                     Lengths (A (I)),
                     Lengths (A (J))))))
      with
        Ghost,
        Pre =>
          Model.Supported (Text)
          and then Factors.Layout (Rows, N)
          and then Lengths'First = 1
          and then Lengths'Length = N
          and then (for all L of Lengths => L <= BWT.Max_Length);

      procedure Compact_LMS
      with
        Inline,
        Pre  =>
          Model.Supported (Text)
          and then Factors.Layout (Rows, N)
          and then (for all L of Names => L <= BWT.Max_Length)
          and then LMS_Order (SA, Names)
          and then Permutation (SA)
          and then SA'Length = N
          and then M = 0
          and then (for all P in 1 .. N =>
                      (Names (P) > 0) = (LMS (P) and then not Special (P)))
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0
                       then P < N and then Names (P + 1) = 0)),
        Post =>
          M <= N / 2
          and then (for all I in 1 .. M =>
                      SA (I) in 1 .. N and then Names (SA (I)) > 0)
          and then (for all I in 1 .. M =>
                      (for all J in 1 .. M =>
                         (if I /= J then SA (I) /= SA (J))))
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0
                       then (for some I in 1 .. M => SA (I) = P)))
          and then (for all I in 1 .. M =>
                      (for all J in I + 1 .. M =>
                         BWT_Induced.Positions.Inverse (SA'Old) (SA (I))
                         < BWT_Induced.Positions.Inverse (SA'Old) (SA (J))))
          and then (for all I in 1 .. M =>
                      (for all J in I .. M =>
                         Keys.Key_LE
                           (Text,
                            Rows (SA (I)),
                            Rows (SA (J)),
                            Names (SA (I)),
                            Names (SA (J)))));

      procedure Compact_LMS is
         Original  : constant Numbers := SA
         with Ghost;
         Old_Order : constant Numbers :=
           BWT_Induced.Positions.Inverse (Original)
         with Ghost;
         procedure Transfer with Ghost is
         begin
            for I in 1 .. M loop
               for J in I .. M loop
                  declare
                     A : constant Positive := Old_Order (SA (I));
                     B : constant Positive := Old_Order (SA (J));
                  begin
                     pragma
                       Assert
                         (A <= B
                            and then Original (A) = SA (I)
                            and then Original (B) = SA (J));
                     pragma
                       Assert
                         (Keys.Key_LE
                            (Text,
                             Rows (Original (A)),
                             Rows (Original (B)),
                             Names (Original (A)),
                             Names (Original (B))));
                  end;
                  pragma
                    Loop_Invariant
                      (for all K in I .. J =>
                         Keys.Key_LE
                           (Text,
                            Rows (SA (I)),
                            Rows (SA (K)),
                            Names (SA (I)),
                            Names (SA (K))));
               end loop;
               pragma
                 Loop_Invariant
                   (for all H in 1 .. I =>
                      (for all K in H .. M =>
                         Keys.Key_LE
                           (Text,
                            Rows (SA (H)),
                            Rows (SA (K)),
                            Names (SA (H)),
                            Names (SA (K)))));
            end loop;
         end Transfer;
      begin
         for I in 1 .. N loop
            pragma Loop_Invariant (M < I);
            pragma
              Loop_Invariant (for all J in I .. N => SA (J) = Original (J));
            pragma
              Loop_Invariant
                (for all J in 1 .. M =>
                   SA (J) in 1 .. N
                   and then Names (SA (J)) > 0
                   and then Old_Order (SA (J)) < I);
            pragma
              Loop_Invariant
                (for all J in 1 .. M =>
                   (for all K in J + 1 .. M =>
                      Old_Order (SA (J)) < Old_Order (SA (K))));
            pragma
              Loop_Invariant
                (for all P in 1 .. N =>
                   (if Names (P) > 0 and then Old_Order (P) < I
                    then (for some J in 1 .. M => SA (J) = P)));
            if SA (I) /= 0 and then LMS (SA (I)) and then not Special (SA (I))
            then
               M := M + 1;
               SA (M) := SA (I);
            end if;
         end loop;
         Transfer;
         BWT_Induced.Positions.Half_Bound (SA, Names, M);
      end Compact_LMS;

      function Classified return Boolean
      is (Model.Supported (Text)
          and then Model.Factorization (Text, Rows)
          and then Factors.Matches (Ends, Rows)
          and then (for all P in 1 .. N =>
                      Starts (P) = (Ends (P) > 0)
                      and then Special (P) = (Ends (P) = P)
                      and then (if Starts (P) then S_Type (P))
                      and then S_Type (P)
                               = Model.LE
                                   (Text,
                                    Rows (P),
                                    Model.Next_Rotation (Rows (P)),
                                    2 * N)
                      and then (Names (P) > 0)
                               = (LMS (P) and then not Special (P))))
      with Ghost;

      --  Finite suffix sorting has a single factor, including at recursive
      --  levels. Its start can be recognized without a random bitmap read.
      function Factor_Start (P : Positive) return Boolean
      is (if One_Factor then P = 1 else Starts (P))
      with
        Inline,
        Pre  => Classified and then P in 1 .. N,
        Post => Factor_Start'Result = Starts (P);

      --  A bank records its physical rows by inverse slot. Each unequal-head
      --  comparison is immediate. Equal-head induced pairs reduce to earlier
      --  source slots in the L bank or later source slots in the S bank.
      function Bank_Shapes (Slots, Spans : Numbers) return Boolean
      is (Slots'First = 1
          and then Slots'Length = N
          and then Spans'First = 1
          and then Spans'Length = N
          and then (for all V of Slots => V <= N)
          and then (for all L of Spans => L <= BWT.Max_Length))
      with Ghost;

      function Is_Induced (P : Positive; Head : Boolean) return Boolean
      is (if Head then not S_Type (P) else S_Type (P) and then not Special (P))
      with Ghost, Pre => P in 1 .. N;

      function Row_Span (P : Positive; Head : Boolean) return Natural
      is (if Head and then S_Type (P)
          then 0
          else Path_Lengths.Distance (Rows, Names, P))
      with
        Ghost,
        Pre  => Classified and then P in 1 .. N,
        Post => Row_Span'Result <= BWT.Max_Length;

      function Span_Table (Head : Boolean) return Numbers
      with
        Ghost,
        Pre  => Classified,
        Post =>
          Span_Table'Result'First = 1
          and then Span_Table'Result'Length = N
          and then (for all L of Span_Table'Result => L <= BWT.Max_Length)
          and then (for all P in 1 .. N =>
                      Span_Table'Result (P) = Row_Span (P, Head));
      function Span_Table (Head : Boolean) return Numbers is
         Values : Numbers (1 .. N) := (others => 0);
      begin
         for P in 1 .. N loop
            Values (P) := Row_Span (P, Head);
            pragma Loop_Invariant (for all L of Values => L <= BWT.Max_Length);
            pragma
              Loop_Invariant
                (for all Q in 1 .. P => Values (Q) = Row_Span (Q, Head));
         end loop;
         return Values;
      end Span_Table;

      procedure Span_Parent (P : Positive; Head : Boolean)
      with
        Ghost,
        Pre  => Classified and then P in 1 .. N and then Is_Induced (P, Head),
        Post =>
          Row_Span (P, Head) = Row_Span (Factors.Next_Pos (Rows, P), Head) + 1;
      procedure Span_Parent (P : Positive; Head : Boolean) is
         use type BWT.Rotation;
         Q : constant Positive := Factors.Next_Pos (Rows, P);
      begin
         Factors.Neighbors (Ends, Rows, P);
         pragma Assert (Rows (P).Length > 1);
         Path_Lengths.Step (Rows, Names, P);
         if Starts (Q) then
            pragma Assert (Q = Rows (P).First);
            pragma Assert (P = Path_Lengths.Last (Rows (P)));
            pragma Assert (Q /= P and then Rows (P).Offset > 0);
            pragma Assert (not Model.LE (Text, Rows (P), Rows (Q), 2 * N));
            pragma Assert (Head);
         else
            pragma Assert (Q = P + 1);
            if Head and then S_Type (Q) then
               pragma Assert (Names (Q) > 0);
            else
               pragma Assert (Names (Q) = 0);
            end if;
         end if;
      end Span_Parent;

      procedure Head_Class (P : Positive)
      with
        Ghost,
        Pre  => Classified and then P in 1 .. N,
        Post =>
          Model.Letter (Text, Rows (P), 0) = Text (P)
          and then Keys.Phase (Text, Rows (P), 0)
                   = (if not S_Type (P)
                      then 0
                      elsif Special (P)
                      then 1
                      else 2);
      procedure Head_Class (P : Positive) is
         use type BWT.Rotation;
      begin
         Keys.Current_Phase (Text, Rows (P));
         Model.Letter_Zero (Text, Rows (P));
         if Rows (P).Length > 1 then
            Model.Strict_Type (Text, Rows, P);
            Model.Order_Laws
              (Text, Rows (P), Model.Next_Rotation (Rows (P)), 2 * N);
         else
            pragma Assert (Rows (P) = Model.Next_Rotation (Rows (P)));
         end if;
      end Head_Class;

      function Bank_LE
        (Spans : Numbers; P, Q : Positive; Periodic : Boolean) return Boolean
      is (if Periodic
          then Model.Key_LE (Text, Rows (P), Rows (Q))
          else Keys.Key_LE (Text, Rows (P), Rows (Q), Spans (P), Spans (Q)))
      with
        Ghost,
        Pre =>
          Classified
          and then P in 1 .. N
          and then Q in 1 .. N
          and then Spans'First = 1
          and then Spans'Length = N
          and then Spans (P) <= BWT.Max_Length
          and then Spans (Q) <= BWT.Max_Length;

      function Bank_Parents
        (Slots, Spans : Numbers; Head : Boolean) return Boolean
      is (for all P in 1 .. N =>
            (if Slots (P) > 0 and then Is_Induced (P, Head)
             then
               Slots (Factors.Next_Pos (Rows, P)) in 1 .. N
               and then (if Head
                         then Slots (Factors.Next_Pos (Rows, P)) < Slots (P)
                         else Slots (P) < Slots (Factors.Next_Pos (Rows, P)))
               and then Spans (P) = Spans (Factors.Next_Pos (Rows, P)) + 1))
      with Ghost, Pre => Classified and then Bank_Shapes (Slots, Spans);

      function Raw_Pair_Rule
        (Slots, Spans : Numbers; Head, Periodic : Boolean; P, Q : Positive)
         return Boolean
      is (if Slots (P) > 0 and then Slots (P) < Slots (Q)
          then
            Keys.Token_LE (Text, Rows (P), Rows (Q), 0)
            and then (if Keys.Token_Equal (Text, Rows (P), Rows (Q), 0)
                      then
                        Is_Induced (P, Head) = Is_Induced (Q, Head)
                        and then (if Is_Induced (P, Head)
                                  then
                                    Slots (Factors.Next_Pos (Rows, P))
                                    < Slots (Factors.Next_Pos (Rows, Q))
                                  else Bank_LE (Spans, P, Q, Periodic))))
      with
        Ghost,
        Pre =>
          Classified
          and then Bank_Shapes (Slots, Spans)
          and then P in 1 .. N
          and then Q in 1 .. N;

      function Pair_Rule
        (Slots, Spans : Numbers; Head, Periodic : Boolean; P, Q : Positive)
         return Boolean
      is (Raw_Pair_Rule (Slots, Spans, Head, Periodic, P, Q))
      with
        Ghost,
        Pre      =>
          Classified
          and then Bank_Shapes (Slots, Spans)
          and then P in 1 .. N
          and then Q in 1 .. N,
        Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

      function Bank_Pairs
        (Slots, Spans : Numbers; Head, Periodic : Boolean) return Boolean
      is (for all P in 1 .. N =>
            (for all Q in 1 .. N =>
               Pair_Rule (Slots, Spans, Head, Periodic, P, Q)))
      with Ghost, Pre => Classified and then Bank_Shapes (Slots, Spans);

      function Bank_Sorted
        (Slots, Spans : Numbers; Periodic : Boolean) return Boolean
      is (for all P in 1 .. N =>
            (for all Q in 1 .. N =>
               (if Slots (P) > 0 and then Slots (P) < Slots (Q)
                then Bank_LE (Spans, P, Q, Periodic))))
      with Ghost, Pre => Classified and then Bank_Shapes (Slots, Spans);

      procedure Solve_Bank (Slots, Spans : Numbers; Head, Periodic : Boolean)
      with
        Ghost,
        Pre  =>
          Classified
          and then Bank_Shapes (Slots, Spans)
          and then Bank_Parents (Slots, Spans, Head)
          and then Bank_Pairs (Slots, Spans, Head, Periodic),
        Post => Bank_Sorted (Slots, Spans, Periodic);

      procedure Solve_Bank (Slots, Spans : Numbers; Head, Periodic : Boolean)
      is
         use type BWT.Rotation;

         procedure Read_Parent (R : Positive)
         with
           Pre  =>
             Classified
             and then Bank_Shapes (Slots, Spans)
             and then Bank_Parents (Slots, Spans, Head)
             and then R in 1 .. N
             and then Slots (R) > 0
             and then Is_Induced (R, Head),
           Post =>
             Slots (Factors.Next_Pos (Rows, R)) in 1 .. N
             and then (if Head
                       then Slots (Factors.Next_Pos (Rows, R)) < Slots (R)
                       else Slots (R) < Slots (Factors.Next_Pos (Rows, R)))
             and then Spans (R) = Spans (Factors.Next_Pos (Rows, R)) + 1;
         procedure Read_Parent (R : Positive) is
         begin
            null;
         end Read_Parent;

         procedure Open_Pair (P, Q : Positive)
         with
           Pre  =>
             Classified
             and then Bank_Shapes (Slots, Spans)
             and then P in 1 .. N
             and then Q in 1 .. N
             and then Pair_Rule (Slots, Spans, Head, Periodic, P, Q),
           Post => Raw_Pair_Rule (Slots, Spans, Head, Periodic, P, Q);
         procedure Open_Pair (P, Q : Positive) is
            pragma
              Annotate
                (GNATprove,
                 Unhide_Info,
                 "Expression_Function_Body",
                 Pair_Rule);
         begin
            null;
         end Open_Pair;

         procedure Pair (P, Q : Positive)
         with
           Pre                =>
             Classified
             and then Bank_Shapes (Slots, Spans)
             and then Bank_Parents (Slots, Spans, Head)
             and then Bank_Pairs (Slots, Spans, Head, Periodic)
             and then P in 1 .. N
             and then Q in 1 .. N
             and then Slots (P) > 0
             and then Slots (P) < Slots (Q),
           Post               => Bank_LE (Spans, P, Q, Periodic),
           Subprogram_Variant =>
             (Decreases => (if Head then Slots (Q) else N - Slots (P)));

         procedure Pair (P, Q : Positive) is
            A : constant BWT.Rotation := Rows (P);
            B : constant BWT.Rotation := Rows (Q);
         begin
            pragma Assert (Pair_Rule (Slots, Spans, Head, Periodic, P, Q));
            Open_Pair (P, Q);
            pragma Assert (Keys.Token_LE (Text, A, B, 0));
            if not Keys.Token_Equal (Text, A, B, 0) then
               if Periodic then
                  Keys.Periodic_Head_Order (Text, Rows, P, Q);
               else
                  Keys.Head_Order (Text, A, B, Spans (P), Spans (Q));
               end if;
            elsif Is_Induced (P, Head) then
               declare
                  X : constant Positive := Factors.Next_Pos (Rows, P);
                  Y : constant Positive := Factors.Next_Pos (Rows, Q);
               begin
                  pragma Assert (Is_Induced (Q, Head));
                  Read_Parent (P);
                  Read_Parent (Q);
                  pragma Assert (Slots (X) > 0 and then Slots (X) < Slots (Y));
                  pragma
                    Assert
                      (if Head
                         then Slots (Y) < Slots (Q)
                         else Slots (P) < Slots (X));
                  pragma
                    Assert
                      (Spans (P) = Spans (X) + 1
                         and then Spans (Q) = Spans (Y) + 1);
                  Pair (X, Y);
                  Factors.Neighbors (Ends, Rows, P);
                  Factors.Neighbors (Ends, Rows, Q);
                  if Periodic then
                     Factors.Neighbors (Ends, Rows, X);
                     Factors.Neighbors (Ends, Rows, Y);
                     pragma
                       Assert
                         (BWT.Previous (Rows (X)) = A
                            and then BWT.Previous (Rows (Y)) = B);
                     Model.Shift_Letter (Text, Rows (X), 0);
                     Model.Shift_Letter (Text, Rows (Y), 0);
                     Model.Induce_Order (Text, Rows, X, Y);
                  else
                     Keys.Current_Phase (Text, A);
                     Keys.Current_Phase (Text, B);
                     pragma
                       Assert
                         (Spans (P) = Spans (X) + 1
                            and then Spans (Q) = Spans (Y) + 1);
                     Keys.Prepend (Text, A, B, Spans (X), Spans (Y));
                     pragma
                       Assert (Keys.Key_LE (Text, A, B, Spans (P), Spans (Q)));
                  end if;
               end;
            else
               pragma Assert (Pair_Rule (Slots, Spans, Head, Periodic, P, Q));
               pragma Assert (Bank_LE (Spans, P, Q, Periodic));
            end if;
         end Pair;
      begin
         for P in 1 .. N loop
            for Q in 1 .. N loop
               if Slots (P) > 0 and then Slots (P) < Slots (Q) then
                  Pair (P, Q);
               end if;
               pragma
                 Loop_Invariant
                   (for all R in 1 .. Q =>
                      (if Slots (P) > 0 and then Slots (P) < Slots (R)
                       then Bank_LE (Spans, P, R, Periodic)));
            end loop;
            pragma
              Loop_Invariant
                (for all R in 1 .. P =>
                   (for all T in 1 .. N =>
                      (if Slots (R) > 0 and then Slots (R) < Slots (T)
                       then Bank_LE (Spans, R, T, Periodic))));
         end loop;
      end Solve_Bank;

      --  The inverse row table records the actual source of each induced L row.
      --  The source is earlier in the scan. Equal-symbol L rows preserve source
      --  order. Singletons follow them, in reverse text order.
      function L_Chronology (Visited, At_Slot : Numbers) return Boolean
      is (for all P in 1 .. N =>
            (if Visited (P) > 0
             then
               (if not S_Type (P)
                then
                  At_Slot (Factors.Next_Pos (Rows, P)) in 1 .. At_Slot (P) - 1)
               and then (for all Q in 1 .. N =>
                           (if Visited (Q) > 0 and then Text (P) = Text (Q)
                            then
                              (if not S_Type (P) and then Special (Q)
                               then At_Slot (P) < At_Slot (Q))
                              and then (if Special (P)
                                          and then Special (Q)
                                          and then P > Q
                                        then At_Slot (P) < At_Slot (Q))
                              and then (if not S_Type (P)
                                          and then not S_Type (Q)
                                          and then At_Slot (P) < At_Slot (Q)
                                        then
                                          At_Slot (Factors.Next_Pos (Rows, P))
                                          < At_Slot
                                              (Factors.Next_Pos (Rows, Q)))))))
      with
        Ghost,
        Pre =>
          Text'First = 1
          and then Factors.Layout (Rows, N)
          and then Visited'First = 1
          and then Visited'Length = N
          and then At_Slot'First = 1
          and then At_Slot'Length = N;

      --  Inject singleton factors at their bucket heads, then induce L rows.
      procedure Induce_L
      with
        Inline,
        Pre  => Classified and then Placing.Seeded (Text, Names, Bounds, SA),
        Post =>
          Placing.Occupied (Text, Names, Bounds, SA, Cursor, Seen, Loc)
          and then L_Chronology (Seen, Loc)
          and then (for all I in SA'Range =>
                      (if SA'Old (I) > 0 then SA (I) = SA'Old (I)))
          and then (for all P in 1 .. N =>
                      (Seen (P) > 0) = (not S_Type (P) or else Special (P)))
          and then Partial_Permutation (SA)
          and then (for all I in SA'Range =>
                      (if SA (I) > 0
                       then Placing.In_Bucket (Text, Bounds, SA (I), I)))
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0
                         or else not S_Type (P)
                         or else Special (P)
                       then (for some I in SA'Range => SA (I) = P)))
          and then (for all I in SA'Range =>
                      (if SA (I) > 0
                       then
                         Names (SA (I)) > 0
                         or else not S_Type (SA (I))
                         or else Special (SA (I))));

      procedure Induce_L is
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Placing.Occupied);
         use type BWT.Rotation;
         Initial_Bank : constant Numbers := SA
         with Ghost;
         Special_Pos  : Natural := N;
         P            : Natural;
         Owner        : Numbers (1 .. N) := (others => 0)
         with Ghost;

         function L_Head_State return Boolean
         is (Placing.Occupied (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then L_Chronology (Seen, Loc))
         with
           Ghost,
           Pre      => Classified,
           Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

         procedure Seal_L_Heads
         with
           Ghost,
           Pre  =>
             Classified
             and then Placing.Occupied
                        (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then L_Chronology (Seen, Loc),
           Post => L_Head_State;
         procedure Seal_L_Heads is
            pragma
              Annotate
                (GNATprove,
                 Unhide_Info,
                 "Expression_Function_Body",
                 L_Head_State);
         begin
            null;
         end Seal_L_Heads;

         procedure Open_L_Heads
         with
           Ghost,
           Pre  => Classified and then L_Head_State,
           Post =>
             Placing.Occupied (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then L_Chronology (Seen, Loc);
         procedure Open_L_Heads is
            pragma
              Annotate
                (GNATprove,
                 Unhide_Info,
                 "Expression_Function_Body",
                 L_Head_State);
         begin
            null;
         end Open_L_Heads;

         procedure Start_L_Heads
         with
           Pre  =>
             Classified and then Placing.Seeded (Text, Names, Bounds, SA),
           Post =>
             L_Head_State
             and then Cursor = Bounds
             and then (for all R of Seen => R = 0);
         procedure Start_L_Heads is
            pragma
              Annotate
                (GNATprove,
                 Hide_Info,
                 "Expression_Function_Body",
                 Placing.Occupied);
         begin
            Cursor := Bounds;
            Placing.Start (Text, Names, Bounds, SA, Cursor, Seen, Loc);
            Seal_L_Heads;
         end Start_L_Heads;

         procedure Place_Head (P, Source : Positive)
         with
           Inline,
           Pre  =>
             Classified
             and then Placing.Occupied
                        (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then P in 1 .. N
             and then Names (P) = 0
             and then Seen (P) = 0
             and then L_Chronology (Seen, Loc)
             and then (if not S_Type (P)
                       then
                         Loc (Factors.Next_Pos (Rows, P)) = Source
                         and then Source < Cursor (Symbol'Pos (Text (P)) + 1)
                         and then (for all R in 1 .. N =>
                                     (if Seen (R) > 0
                                        and then Text (R) = Text (P)
                                      then
                                        not Special (R)
                                        and then (if not S_Type (R)
                                                  then
                                                    Loc
                                                      (Factors.Next_Pos
                                                         (Rows, R))
                                                    < Source)))
                       else
                         Special (P)
                         and then (for all R in 1 .. N =>
                                     (if Seen (R) > 0 and then Special (R)
                                      then R > P))),
           Post =>
             Placing.Occupied (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then L_Chronology (Seen, Loc)
             and then (for all I in SA'Range =>
                         (if SA'Old (I) > 0 then SA (I) = SA'Old (I)))
             and then (for all I in SA'Range =>
                         SA (I)
                         = (if I = Cursor'Old (Symbol'Pos (Text (P)) + 1)
                            then P
                            else SA'Old (I)))
             and then (for all C in Cursor'Range =>
                         Cursor (C)
                         = Cursor'Old (C)
                           + Boolean'Pos (C = Symbol'Pos (Text (P)) + 1))
             and then (for all Q in Seen'Range =>
                         Seen (Q) = (if Q = P then 1 else Seen'Old (Q)))
             and then (for all Q in Loc'Range =>
                         Loc (Q)
                         = (if Q = P
                            then Cursor'Old (Symbol'Pos (Text (P)) + 1)
                            else Loc'Old (Q)))
             and then (for all J in
                         1 .. Cursor'Old (Symbol'Pos (Text (P)) + 1) - 1 =>
                         SA (J) = SA'Old (J))
             and then (for all Q in Seen'Range =>
                         (if Seen'Old (Q) > 0 then Seen (Q) > 0))
             and then (for all C in Cursor'Range =>
                         Cursor (C) >= Cursor'Old (C));

         procedure Place_Head (P, Source : Positive) is
            Old_Loc    : constant Numbers := Loc
            with Ghost;
            Old_Seen   : constant Numbers := Seen
            with Ghost;
            Old_SA     : constant Numbers := SA
            with Ghost;
            Old_Cursor : constant Numbers := Cursor
            with Ghost;
            C          : constant Positive := Symbol'Pos (Text (P)) + 1;
         begin
            pragma Assert (Old_Loc (P) = 0);
            pragma
              Assert
                (for all R in 1 .. N =>
                   (if Old_Seen (R) > 0 and then not S_Type (R)
                    then Factors.Next_Pos (Rows, R) /= P));
            pragma
              Assert
                (for all R in 1 .. N =>
                   (if Old_Seen (R) > 0 and then Text (R) = Text (P)
                    then Old_Loc (R) < Cursor (C)));
            Placing.Free_Head (Text, Names, Bounds, SA, Cursor, Seen, Loc, P);
            SA (Cursor (C)) := P;
            Cursor (C) := Cursor (C) + 1;
            Placing.Inserted
              (Text,
               Names,
               Bounds,
               Old_SA,
               Old_Cursor,
               SA,
               Cursor,
               Seen,
               Loc,
               P);
            pragma
              Assert
                (for all R in 1 .. N =>
                   (if Old_Seen (R) > 0 and then not S_Type (R)
                    then
                      Loc (Factors.Next_Pos (Rows, R))
                      = Old_Loc (Factors.Next_Pos (Rows, R))));
            pragma
              Assert
                (for all R in 1 .. N =>
                   (if Old_Seen (R) > 0 and then Text (R) = Text (P)
                    then Loc (R) < Loc (P)));
            pragma
              Assert
                (if not S_Type (P)
                   then Loc (Factors.Next_Pos (Rows, P)) = Source);
         end Place_Head;

         procedure Before_L (P, I : Positive)
         with
           Ghost,
           Pre  =>
             Classified
             and then Placing.Occupied
                        (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then P in 1 .. N
             and then I in 1 .. N
             and then not S_Type (P)
             and then SA (I) = Factors.Next_Pos (Rows, P)
             and then L_Chronology (Seen, Loc)
             and then (for all R in 1 .. N =>
                         (if Special (R) and then Seen (R) > 0
                          then Loc (R) <= I))
             and then (for all Q in 1 .. N =>
                         (if Seen (Q) > 0 and then not S_Type (Q)
                          then
                            Owner (Q) in 1 .. I - 1
                            and then SA (Owner (Q))
                                     = Factors.Next_Pos (Rows, Q))),
           Post =>
             Seen (P) = 0
             and then Names (P) = 0
             and then Cursor (Symbol'Pos (Text (P)) + 1) > I
             and then (for all R in 1 .. N =>
                         (if Special (R) and then Seen (R) > 0
                          then Text (P) /= Text (R)));

         procedure Before_L (P, I : Positive) is
            Q : constant Positive := Factors.Next_Pos (Rows, P);
         begin
            Factors.Neighbors (Ends, Rows, P);
            if Seen (P) > 0 then
               pragma Assert (Owner (P) < I and then SA (Owner (P)) = SA (I));
               pragma Assert (False);
            end if;
            Model.Adjacent_Order (Text, Rows (P));
            Model.Letter_Zero (Text, Rows (P));
            Model.Letter_Zero (Text, Rows (Q));
            pragma Assert (Text (P) >= Text (Q));
            if Text (P) > Text (Q) then
               Placing.Later_Bucket (Text, Bounds, P, Q, I);
            else
               pragma Assert (not S_Type (Q));
               pragma
                 Assert
                   (Names (Q) = 0 and then Seen (Q) > 0 and then Loc (Q) = I);
               pragma Assert (I < Cursor (Symbol'Pos (Text (Q)) + 1));
            end if;
            for R in 1 .. N loop
               if Special (R)
                 and then Seen (R) > 0
                 and then Text (R) = Text (P)
               then
                  pragma Assert (Loc (R) <= I);
                  if Text (P) > Text (Q) then
                     pragma
                       Assert (Loc (R) >= Bounds (Symbol'Pos (Text (P)) + 1));
                  else
                     pragma Assert (Loc (Q) < Loc (R));
                  end if;
                  pragma Assert (False);
               end if;
               pragma
                 Loop_Invariant
                   (for all V in 1 .. R =>
                      (if Special (V) and then Seen (V) > 0
                       then Text (P) /= Text (V)));
            end loop;
         end Before_L;

         procedure Place_L_Row (P, I : Positive)
         with
           Pre  =>
             Classified
             and then Placing.Occupied
                        (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then L_Chronology (Seen, Loc)
             and then P <= N
             and then I <= N
             and then not S_Type (P)
             and then SA (I) = Factors.Next_Pos (Rows, P)
             and then Special_Pos <= N
             and then (if Special_Pos > 0
                       then
                         Special (Special_Pos)
                         and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1)
                                  > I)
             and then (for all R in 1 .. N =>
                         (if Special (R) and then Seen (R) > 0
                          then Loc (R) <= I))
             and then (for all R in 1 .. N =>
                         (if Seen (R) > 0
                          then not S_Type (R) or else Special (R)))
             and then (for all R in 1 .. N =>
                         (if Special (R)
                          then (Seen (R) > 0) = (R > Special_Pos)))
             and then (for all R in 1 .. N =>
                         (if Seen (R) > 0 and then not S_Type (R)
                          then
                            Owner (R) in 1 .. I - 1
                            and then SA (Owner (R))
                                     = Factors.Next_Pos (Rows, R)))
             and then (for all J in 1 .. I - 1 =>
                         (if SA (J) > 0
                            and then not S_Type (Factors.Prev (Rows, SA (J)))
                          then Seen (Factors.Prev (Rows, SA (J))) > 0)),
           Post =>
             Placing.Occupied (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then L_Chronology (Seen, Loc)
             and then (for all V of SA => V <= N)
             and then (if Special_Pos > 0
                       then Cursor (Symbol'Pos (Text (Special_Pos)) + 1) > I)
             and then (for all R in 1 .. N =>
                         (if Special (R) and then Seen (R) > 0
                          then Loc (R) <= I))
             and then (for all R in 1 .. N =>
                         (if Seen (R) > 0
                          then not S_Type (R) or else Special (R)))
             and then (for all R in 1 .. N =>
                         (if Special (R)
                          then (Seen (R) > 0) = (R > Special_Pos)))
             and then (for all J in SA'Range =>
                         (if SA'Old (J) > 0 then SA (J) = SA'Old (J)))
             and then (for all R in 1 .. N =>
                         (if Seen (R) > 0 and then not S_Type (R)
                          then
                            Owner (R) in 1 .. I
                            and then SA (Owner (R))
                                     = Factors.Next_Pos (Rows, R)))
             and then (for all J in 1 .. I =>
                         (if SA (J) > 0
                            and then not S_Type (Factors.Prev (Rows, SA (J)))
                          then Seen (Factors.Prev (Rows, SA (J))) > 0));
         procedure Place_L_Row (P, I : Positive) is
            Q              : constant Positive := Factors.Next_Pos (Rows, P)
            with Ghost;
            Previous_SA    : constant Numbers := SA
            with Ghost;
            Previous_Seen  : constant Numbers := Seen
            with Ghost;
            Previous_Owner : constant Numbers := Owner
            with Ghost;
            procedure Carry_Owners with Ghost is
            begin
               for R in 1 .. N loop
                  if Seen (R) > 0 and then not S_Type (R) and then R /= P then
                     pragma
                       Assert
                         (Previous_Seen (R) > 0
                            and then Owner (R) = Previous_Owner (R));
                     pragma Assert (Owner (R) in 1 .. I - 1);
                     pragma
                       Assert
                         (Previous_SA (Owner (R))
                            = Factors.Next_Pos (Rows, R));
                     pragma Assert (SA (Owner (R)) = Previous_SA (Owner (R)));
                  end if;
                  pragma
                    Loop_Invariant
                      (for all T in 1 .. R =>
                         (if Seen (T) > 0 and then not S_Type (T)
                          then
                            Owner (T) in 1 .. I
                            and then SA (Owner (T))
                                     = Factors.Next_Pos (Rows, T)));
               end loop;
            end Carry_Owners;
         begin
            Before_L (P, I);
            Factors.Neighbors (Ends, Rows, P);
            pragma Assert (not Special (P));
            pragma Assert (Loc (Q) = I);
            pragma
              Assert
                (for all R in 1 .. N =>
                   (if Seen (R) > 0 and then not S_Type (R)
                    then Loc (Factors.Next_Pos (Rows, R)) = Owner (R)));
            Place_Head (P, I);
            Owner (P) := I;
            pragma
              Assert
                (SA (I) = Q
                   and then Seen (P) > 0
                   and then Factors.Prev (Rows, Q) = P);
            pragma Assert (for all J in 1 .. I => SA (J) = Previous_SA (J));
            Carry_Owners;
            pragma
              Assert
                (for all J in 1 .. I - 1 =>
                   (if SA (J) > 0
                      and then not S_Type (Factors.Prev (Rows, SA (J)))
                    then Seen (Factors.Prev (Rows, SA (J))) > 0));
         end Place_L_Row;

         procedure Skip_Special
         with
           Inline,
           Pre  => N <= BWT.Max_Length and then Special_Pos <= N,
           Post =>
             Special_Pos <= Special_Pos'Old
             and then (if Special_Pos > 0 then Special (Special_Pos))
             and then (for all Q in Special_Pos + 1 .. Special_Pos'Old =>
                         not Special (Q));

         procedure Skip_Special is
         begin
            while Special_Pos > 0 and then not Special (Special_Pos) loop
               pragma Loop_Invariant (Special_Pos <= Special_Pos'Loop_Entry);
               pragma
                 Loop_Invariant
                   (for all Q in Special_Pos + 1 .. Special_Pos'Loop_Entry =>
                      not Special (Q));
               pragma Loop_Variant (Decreases => Special_Pos);
               Special_Pos := Special_Pos - 1;
            end loop;
         end Skip_Special;
         procedure Place_Specials (I : Positive)
         with
           Inline,
           Pre  =>
             Classified
             and then Placing.Occupied
                        (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then L_Chronology (Seen, Loc)
             and then (for all R in 1 .. N =>
                         (if Special (R) and then Seen (R) > 0
                          then Loc (R) < I))
             and then I in 1 .. N
             and then Special_Pos <= N
             and then (if Special_Pos > 0
                       then
                         Special (Special_Pos)
                         and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1)
                                  >= I)
             and then (for all Q in 1 .. N =>
                         (if Seen (Q) > 0
                          then not S_Type (Q) or else Special (Q)))
             and then (for all Q in 1 .. N =>
                         (if Special (Q)
                          then (Seen (Q) > 0) = (Q > Special_Pos))),
           Post =>
             Placing.Occupied (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then L_Chronology (Seen, Loc)
             and then (for all R in 1 .. N =>
                         (if Special (R) and then Seen (R) > 0
                          then Loc (R) <= I))
             and then Special_Pos <= N
             and then (if Special_Pos > 0
                       then
                         Special (Special_Pos)
                         and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1)
                                  > I)
             and then (for all Q in 1 .. N =>
                         (if Seen (Q) > 0
                          then not S_Type (Q) or else Special (Q)))
             and then (for all Q in 1 .. N =>
                         (if Special (Q)
                          then (Seen (Q) > 0) = (Q > Special_Pos)))
             and then (for all J in SA'Range =>
                         (if SA'Old (J) > 0 then SA (J) = SA'Old (J)))
             and then (for all J in 1 .. I - 1 => SA (J) = SA'Old (J))
             and then (for all Q in 1 .. N =>
                         (if not Special (Q) then Seen (Q) = Seen'Old (Q)))
             and then (for all Q in 1 .. N =>
                         (if Seen'Old (Q) > 0 then Seen (Q) > 0))
             and then (for all C in Cursor'Range =>
                         Cursor (C) >= Cursor'Old (C));

         procedure Place_Specials (I : Positive) is
            P : Natural;
         begin
            while Special_Pos > 0
              and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1) = I
            loop
               pragma
                 Loop_Invariant
                   (Placing.Occupied
                      (Text, Names, Bounds, SA, Cursor, Seen, Loc));
               pragma
                 Loop_Invariant
                   (for all J in SA'Range =>
                      (if SA'Loop_Entry (J) > 0
                       then SA (J) = SA'Loop_Entry (J)));
               pragma Loop_Invariant (L_Chronology (Seen, Loc));
               pragma
                 Loop_Invariant
                   (for all R in 1 .. N =>
                      (if Special (R) and then Seen (R) > 0
                       then Loc (R) <= I));
               pragma Loop_Invariant (Special_Pos <= N);
               pragma
                 Loop_Invariant
                   (if Special_Pos > 0
                      then
                        Special (Special_Pos)
                        and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1)
                                 >= I);
               pragma
                 Loop_Invariant
                   (for all Q in 1 .. N =>
                      (if Seen (Q) > 0
                       then not S_Type (Q) or else Special (Q)));
               pragma
                 Loop_Invariant
                   (for all Q in 1 .. N =>
                      (if Special (Q)
                       then (Seen (Q) > 0) = (Q > Special_Pos)));
               pragma
                 Loop_Invariant
                   (for all J in 1 .. I - 1 => SA (J) = SA'Loop_Entry (J));
               pragma
                 Loop_Invariant
                   (for all Q in 1 .. N =>
                      (if not Special (Q)
                       then Seen (Q) = Seen'Loop_Entry (Q)));
               pragma
                 Loop_Invariant
                   (for all Q in 1 .. N =>
                      (if Seen'Loop_Entry (Q) > 0 then Seen (Q) > 0));
               pragma
                 Loop_Invariant
                   (for all C in Cursor'Range =>
                      Cursor (C) >= Cursor'Loop_Entry (C));
               pragma Loop_Variant (Decreases => Special_Pos);
               P := Ends (Special_Pos);
               Place_Head (P, I);
               Special_Pos := Special_Pos - 1;
               Skip_Special;
               if Special_Pos > 0 then
                  Model.Singleton_Order (Text, Rows, Special_Pos, P);
                  if Text (Special_Pos) > Text (P) then
                     Model.Count_Bounds
                       (Text,
                        Symbol'Pos (Text (P)) + 1,
                        Symbol'Pos (Text (Special_Pos)),
                        N);
                  end if;
               end if;
               pragma
                 Assert
                   (if Special_Pos > 0
                      then Cursor (Symbol'Pos (Text (Special_Pos)) + 1) > I);
            end loop;
         end Place_Specials;

         procedure Prepare_L_Slot (I : Positive)
         with
           Pre  =>
             Classified
             and then Placing.Occupied
                        (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then L_Chronology (Seen, Loc)
             and then I <= N
             and then Special_Pos <= N
             and then (if Special_Pos > 0
                       then
                         Special (Special_Pos)
                         and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1)
                                  >= I)
             and then (for all R in 1 .. N =>
                         (if Special (R) and then Seen (R) > 0
                          then Loc (R) < I))
             and then (for all R in 1 .. N =>
                         (if Seen (R) > 0
                          then not S_Type (R) or else Special (R)))
             and then (for all R in 1 .. N =>
                         (if Special (R)
                          then (Seen (R) > 0) = (R > Special_Pos)))
             and then (for all R in 1 .. N =>
                         (if Seen (R) > 0 and then not S_Type (R)
                          then
                            Owner (R) in 1 .. I - 1
                            and then SA (Owner (R))
                                     = Factors.Next_Pos (Rows, R)))
             and then (for all J in 1 .. I - 1 =>
                         (if SA (J) > 0
                            and then not S_Type (Factors.Prev (Rows, SA (J)))
                          then Seen (Factors.Prev (Rows, SA (J))) > 0)),
           Post =>
             L_Head_State
             and then SA'First = 1
             and then SA'Length = N
             and then (for all V of SA => V <= N)
             and then Special_Pos <= N
             and then (if Special_Pos > 0
                       then
                         Special (Special_Pos)
                         and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1)
                                  > I)
             and then (for all R in 1 .. N =>
                         (if Special (R) and then Seen (R) > 0
                          then Loc (R) <= I))
             and then (for all R in 1 .. N =>
                         (if Seen (R) > 0
                          then not S_Type (R) or else Special (R)))
             and then (for all R in 1 .. N =>
                         (if Special (R)
                          then (Seen (R) > 0) = (R > Special_Pos)))
             and then (for all J in SA'Range =>
                         (if SA'Old (J) > 0 then SA (J) = SA'Old (J)))
             and then (for all R in 1 .. N =>
                         (if Seen (R) > 0 and then not S_Type (R)
                          then
                            Owner (R) in 1 .. I - 1
                            and then SA (Owner (R))
                                     = Factors.Next_Pos (Rows, R)))
             and then (for all J in 1 .. I - 1 =>
                         (if SA (J) > 0
                            and then not S_Type (Factors.Prev (Rows, SA (J)))
                          then Seen (Factors.Prev (Rows, SA (J))) > 0));

         procedure Prepare_L_Slot (I : Positive) is
            Prev_Bank    : constant Numbers := SA
            with Ghost;
            Prev_Visited : constant Numbers := Seen
            with Ghost;
            procedure Carry_Scan with Ghost is
            begin
               for R in 1 .. N loop
                  if Seen (R) > 0 and then not S_Type (R) then
                     pragma Assert (not Special (R));
                     pragma Assert (Prev_Visited (R) > 0);
                     pragma Assert (Owner (R) in 1 .. I - 1);
                     pragma
                       Assert
                         (Prev_Bank (Owner (R)) = Factors.Next_Pos (Rows, R));
                     pragma Assert (Prev_Bank (Owner (R)) = SA (Owner (R)));
                  end if;
                  pragma
                    Loop_Invariant
                      (for all Q in 1 .. R =>
                         (if Seen (Q) > 0 and then not S_Type (Q)
                          then
                            Owner (Q) in 1 .. I - 1
                            and then SA (Owner (Q))
                                     = Factors.Next_Pos (Rows, Q)));
               end loop;
               for J in 1 .. I - 1 loop
                  pragma Assert (SA (J) = Prev_Bank (J));
                  if SA (J) > 0
                    and then not S_Type (Factors.Prev (Rows, SA (J)))
                  then
                     pragma
                       Assert (Prev_Visited (Factors.Prev (Rows, SA (J))) > 0);
                     pragma Assert (Seen (Factors.Prev (Rows, SA (J))) > 0);
                  end if;
                  pragma
                    Loop_Invariant
                      (for all K in 1 .. J =>
                         (if SA (K) > 0
                            and then not S_Type (Factors.Prev (Rows, SA (K)))
                          then Seen (Factors.Prev (Rows, SA (K))) > 0));
               end loop;
            end Carry_Scan;
         begin
            Place_Specials (I);
            Seal_L_Heads;
            Carry_Scan;
         end Prepare_L_Slot;

         procedure Extend_L_Prefix (I : Positive)
         with
           Ghost,
           Pre  =>
             Classified
             and then SA'First = 1
             and then SA'Length = N
             and then (for all V of SA => V <= N)
             and then I <= N
             and then (for all J in 1 .. I - 1 =>
                         (if SA (J) > 0
                            and then not S_Type (Factors.Prev (Rows, SA (J)))
                          then Seen (Factors.Prev (Rows, SA (J))) > 0))
             and then (if SA (I) > 0
                         and then not S_Type (Factors.Prev (Rows, SA (I)))
                       then Seen (Factors.Prev (Rows, SA (I))) > 0),
           Post =>
             (for all J in 1 .. I =>
                (if SA (J) > 0
                   and then not S_Type (Factors.Prev (Rows, SA (J)))
                 then Seen (Factors.Prev (Rows, SA (J))) > 0));
         procedure Extend_L_Prefix (I : Positive) is
         begin
            null;
         end Extend_L_Prefix;

         procedure Export_L_Result
         with
           Ghost,
           Pre  =>
             Classified
             and then Placing.Occupied
                        (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then (for all P in 1 .. N =>
                         (Seen (P) > 0)
                         = (not S_Type (P) or else Special (P))),
           Post =>
             Partial_Permutation (SA)
             and then (for all I in SA'Range =>
                         (if SA (I) > 0
                          then Placing.In_Bucket (Text, Bounds, SA (I), I)))
             and then (for all P in 1 .. N =>
                         (if Names (P) > 0
                            or else not S_Type (P)
                            or else Special (P)
                          then (for some I in SA'Range => SA (I) = P)))
             and then (for all I in SA'Range =>
                         (if SA (I) > 0
                          then
                            Names (SA (I)) > 0
                            or else not S_Type (SA (I))
                            or else Special (SA (I))));
         procedure Export_L_Result is
         begin
            Placing.Coverage (Text, Names, Bounds, SA, Cursor, Seen, Loc);
         end Export_L_Result;

         procedure Complete_L
         with
           Ghost,
           Pre  =>
             Classified
             and then Placing.Occupied
                        (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then Special_Pos <= N
             and then (if Special_Pos > 0
                       then
                         Special (Special_Pos)
                         and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1)
                                  > N)
             and then (for all Q in 1 .. N =>
                         (if Special (Q)
                          then (Seen (Q) > 0) = (Q > Special_Pos)))
             and then (for all J in 1 .. N =>
                         (if SA (J) > 0
                            and then not S_Type (Factors.Prev (Rows, SA (J)))
                          then Seen (Factors.Prev (Rows, SA (J))) > 0)),
           Post =>
             (for all Q in 1 .. N =>
                (if not S_Type (Q) or else Special (Q) then Seen (Q) > 0));

         procedure Complete_L is
         begin
            --  Every L chain ends at a seed already present in the array.
            for Q in reverse 1 .. N loop
               Factors.Neighbors (Ends, Rows, Q);
               if not S_Type (Q) then
                  declare
                     R : constant Positive := Factors.Next_Pos (Rows, Q)
                     with Ghost;
                  begin
                     pragma Assert (if S_Type (R) then Names (R) > 0);
                     pragma Assert (Loc (R) > 0);
                     pragma Assert (Seen (Q) > 0);
                  end;
               end if;
               pragma
                 Loop_Invariant
                   (for all R in Q .. N =>
                      (if not S_Type (R) then Seen (R) > 0));
            end loop;
            if Special_Pos > 0 then
               Placing.Free_Head
                 (Text, Names, Bounds, SA, Cursor, Seen, Loc, Special_Pos);
               pragma Assert (False);
            end if;
         end Complete_L;
      begin
         Start_L_Heads;
         if One_Factor and then N > 1 then
            Special_Pos := 0;
         else
            Skip_Special;
         end if;
         for I in 1 .. N loop
            Open_L_Heads;
            Prepare_L_Slot (I);
            Open_L_Heads;
            P := SA (I);
            if P /= 0 then
               declare
                  Q : constant Positive := P
                  with Ghost;
               begin
                  Factors.Neighbors (Ends, Rows, Q);
                  P := (if Factor_Start (P) then Ends (P) else P - 1);
                  if not S_Type (P) then
                     Factors.Neighbors (Ends, Rows, P);
                     pragma Assert (Factors.Next_Pos (Rows, P) = Q);
                     Place_L_Row (P, I);
                     Seal_L_Heads;
                  end if;
               end;
            end if;
            pragma
              Assert
                (if SA (I) > 0
                     and then not S_Type (Factors.Prev (Rows, SA (I)))
                   then Seen (Factors.Prev (Rows, SA (I))) > 0);
            Extend_L_Prefix (I);
            pragma Loop_Invariant (L_Head_State);
            pragma
              Loop_Invariant
                (for all J in SA'Range =>
                   (if Initial_Bank (J) > 0 then SA (J) = Initial_Bank (J)));
            pragma
              Loop_Invariant
                (for all R in 1 .. N =>
                   (if Special (R) and then Seen (R) > 0 then Loc (R) <= I));
            pragma Loop_Invariant (Special_Pos <= N);
            pragma
              Loop_Invariant
                (if Special_Pos > 0
                   then
                     Special (Special_Pos)
                     and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1)
                              > I);
            pragma
              Loop_Invariant
                (for all Q in 1 .. N =>
                   (if Seen (Q) > 0 then not S_Type (Q) or else Special (Q)));
            pragma
              Loop_Invariant
                (for all Q in 1 .. N =>
                   (if Special (Q) then (Seen (Q) > 0) = (Q > Special_Pos)));
            pragma
              Loop_Invariant
                (for all Q in 1 .. N =>
                   (if Seen (Q) > 0 and then not S_Type (Q)
                    then
                      Owner (Q) in 1 .. I
                      and then SA (Owner (Q)) = Factors.Next_Pos (Rows, Q)));
            pragma
              Loop_Invariant
                (for all J in 1 .. I =>
                   (if SA (J) > 0
                      and then not S_Type (Factors.Prev (Rows, SA (J)))
                    then Seen (Factors.Prev (Rows, SA (J))) > 0));
         end loop;
         Open_L_Heads;
         Complete_L;
         Export_L_Result;
      end Induce_L;

      function S_Chronology (Emitted, At_Slot, Source : Numbers) return Boolean
      is (for all P in 1 .. N =>
            (if Emitted (P) > 0
             then
               At_Slot (P) < Source (P)
               and then (for all Q in 1 .. N =>
                           (if Emitted (Q) > 0
                              and then Text (P) = Text (Q)
                              and then At_Slot (P) < At_Slot (Q)
                            then Source (P) < Source (Q)))))
      with
        Ghost,
        Pre =>
          Text'First = 1
          and then Emitted'First = 1
          and then Emitted'Length = N
          and then At_Slot'First = 1
          and then At_Slot'Length = N
          and then Source'First = 1
          and then Source'Length = N;

      function Measured return Boolean
      is (for all P in 1 .. N =>
            (if Names (P) > 0
             then Exact_Span (Names, P, Path_Lengths.Last (Rows (P)))))
      with Ghost, Pre => Classified;

      function Indexed (A : Numbers) return Boolean
      is (A'First = 1 and then A'Length = N)
      with Ghost;

      function Slot_Array (A : Numbers) return Boolean
      is (A'First = 1
          and then A'Length = N
          and then (for all V of A => V <= N))
      with Ghost;

      function Geometry (Slots, Split : Numbers) return Boolean
      is (Placing.Buckets (Text, Bounds)
          and then Slot_Array (Slots)
          and then Split'First = 1
          and then Split'Last = Bounds'Last
          and then (for all P in 1 .. N =>
                      (if Slots (P) > 0
                       then
                         Placing.In_Bucket (Text, Bounds, P, Slots (P))
                         and then (Slots (P)
                                   >= Split (Symbol'Pos (Text (P)) + 1))
                                  = (S_Type (P) and then not Special (P))))
          and then (for all P in 1 .. N =>
                      (for all Q in 1 .. N =>
                         (if Slots (P) > 0
                            and then Slots (Q) > 0
                            and then Text (P) = Text (Q)
                            and then not S_Type (P)
                            and then Special (Q)
                          then Slots (P) < Slots (Q)))))
      with Ghost;

      procedure Seal_Pair
        (Slots, Spans : Numbers; Head, Periodic : Boolean; P, Q : Positive)
      with
        Ghost,
        Pre  =>
          Classified
          and then Bank_Shapes (Slots, Spans)
          and then P in 1 .. N
          and then Q in 1 .. N
          and then Raw_Pair_Rule (Slots, Spans, Head, Periodic, P, Q),
        Post => Pair_Rule (Slots, Spans, Head, Periodic, P, Q);
      procedure Seal_Pair
        (Slots, Spans : Numbers; Head, Periodic : Boolean; P, Q : Positive)
      is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", Pair_Rule);
      begin
         null;
      end Seal_Pair;

      procedure Compare_Slots (Slots, Split : Numbers; P, Q : Positive)
      with
        Ghost,
        Pre  =>
          Classified
          and then Geometry (Slots, Split)
          and then P in 1 .. N
          and then Q in 1 .. N
          and then Slots (P) > 0
          and then Slots (P) < Slots (Q),
        Post =>
          Keys.Token_LE (Text, Rows (P), Rows (Q), 0)
          and then (if Keys.Token_Equal (Text, Rows (P), Rows (Q), 0)
                    then
                      S_Type (P) = S_Type (Q)
                      and then Special (P) = Special (Q)
                      and then Text (P) = Text (Q));
      procedure Compare_Slots (Slots, Split : Numbers; P, Q : Positive) is
      begin
         Head_Class (P);
         Head_Class (Q);
         if Text (P) > Text (Q) then
            Placing.Later_Bucket (Text, Bounds, P, Q, Slots (Q));
            pragma Assert (False);
         end if;
      end Compare_Slots;

      procedure Head_Geometry (Table, Slots, Split, Fixed : Numbers)
      with
        Ghost,
        Pre  =>
          Classified
          and then Placing.Occupied
                     (Text, Names, Bounds, Table, Split, Fixed, Slots)
          and then (for all P in 1 .. N =>
                      (Fixed (P) > 0) = (not S_Type (P) or else Special (P)))
          and then L_Chronology (Fixed, Slots),
        Post => Geometry (Slots, Split);
      procedure Head_Geometry (Table, Slots, Split, Fixed : Numbers) is
      begin
         for P in 1 .. N loop
            if Names (P) > 0 then
               declare
                  C : constant Natural := Symbol'Pos (Text (P));
               begin
                  Placing.Disjoint_Counts (Text, Names, Fixed, C, N);
                  Model.Count_Successor (Text, C, N);
                  pragma Assert (Slots (P) >= Split (C + 1));
               end;
            end if;
            pragma
              Loop_Invariant
                (for all Q in 1 .. P =>
                   (if Names (Q) > 0
                    then Slots (Q) >= Split (Symbol'Pos (Text (Q)) + 1)));
         end loop;
      end Head_Geometry;

      procedure Head_Bank
        (Seed, Table, Slots, Split, Fixed, Spans : Numbers; Periodic : Boolean)
      with
        Ghost,
        Pre  =>
          Classified
          and then Placing.Seeded (Text, Names, Bounds, Seed)
          and then Placing.Occupied
                     (Text, Names, Bounds, Table, Split, Fixed, Slots)
          and then Bank_Shapes (Slots, Spans)
          and then (for all P in 1 .. N => Spans (P) = Row_Span (P, True))
          and then (for all I in 1 .. N =>
                      (if Seed (I) > 0 then Table (I) = Seed (I)))
          and then (for all P in 1 .. N =>
                      (Fixed (P) > 0) = (not S_Type (P) or else Special (P)))
          and then L_Chronology (Fixed, Slots)
          and then (if Periodic then Seeding.Ordered (Text, Rows, Seed)),
        Post => Bank_Sorted (Slots, Spans, Periodic);
      procedure Head_Bank
        (Seed, Table, Slots, Split, Fixed, Spans : Numbers; Periodic : Boolean)
      is
      begin
         Head_Geometry (Table, Slots, Split, Fixed);
         for P in 1 .. N loop
            if Names (P) > 0 then
               pragma Assert (for some I in 1 .. N => Seed (I) = P);
               pragma Assert (Seed (Slots (P)) = P);
            end if;
            if Is_Induced (P, True) then
               Span_Parent (P, True);
            end if;
            pragma
              Loop_Invariant
                (for all R in 1 .. P =>
                   (if Names (R) > 0 then Seed (Slots (R)) = R));
            pragma
              Loop_Invariant
                (for all R in 1 .. P =>
                   (if Is_Induced (R, True)
                    then Spans (R) = Spans (Factors.Next_Pos (Rows, R)) + 1));
         end loop;
         pragma Assert (Bank_Parents (Slots, Spans, True));
         for P in 1 .. N loop
            for Q in 1 .. N loop
               if Slots (P) > 0 and then Slots (P) < Slots (Q) then
                  Compare_Slots (Slots, Split, P, Q);
                  if Keys.Token_Equal (Text, Rows (P), Rows (Q), 0)
                    and then S_Type (P)
                  then
                     if not Periodic then
                        Keys.Equal_Roots (Text, Rows (P), Rows (Q));
                     elsif Special (P) then
                        pragma Assert (Q < P);
                        Model.Singleton_Order (Text, Rows, Q, P);
                     else
                        pragma
                          Assert
                            (Seed (Slots (P)) = P
                               and then Seed (Slots (Q)) = Q);
                        pragma
                          Assert (Model.Key_LE (Text, Rows (P), Rows (Q)));
                     end if;
                  end if;
               end if;
               Seal_Pair (Slots, Spans, True, Periodic, P, Q);
               pragma
                 Loop_Invariant
                   (for all R in 1 .. Q =>
                      Pair_Rule (Slots, Spans, True, Periodic, P, R));
            end loop;
            pragma
              Loop_Invariant
                (for all T in 1 .. P =>
                   (for all R in 1 .. N =>
                      Pair_Rule (Slots, Spans, True, Periodic, T, R)));
         end loop;
         Solve_Bank (Slots, Spans, True, Periodic);
      end Head_Bank;

      procedure Tail_Bank
        (Slots, Split, Fixed, Emitted, Owner, First_Slots, First_Spans, Spans :
           Numbers;
         Periodic                                                             :
           Boolean)
      with
        Ghost,
        Pre  =>
          Classified
          and then Geometry (Slots, Split)
          and then Bank_Shapes (First_Slots, First_Spans)
          and then Bank_Shapes (Slots, Spans)
          and then Indexed (Fixed)
          and then Indexed (Emitted)
          and then Indexed (Owner)
          and then (for all P in 1 .. N =>
                      Slots (P) > 0
                      and then First_Spans (P) = Row_Span (P, True)
                      and then Spans (P) = Row_Span (P, False)
                      and then (Fixed (P) > 0)
                               = (not S_Type (P) or else Special (P))
                      and then (Emitted (P) > 0) = Is_Induced (P, False)
                      and then (if Fixed (P) > 0
                                then Slots (P) = First_Slots (P))
                      and then (if Emitted (P) > 0
                                then P < N and then Owner (P) = Slots (P + 1)))
          and then S_Chronology (Emitted, Slots, Owner)
          and then Bank_Sorted (First_Slots, First_Spans, Periodic),
        Post => Bank_Sorted (Slots, Spans, Periodic);
      procedure Tail_Bank
        (Slots, Split, Fixed, Emitted, Owner, First_Slots, First_Spans, Spans :
           Numbers;
         Periodic                                                             :
           Boolean)
      is
         use type BWT.Rotation;
      begin
         for P in 1 .. N loop
            if Is_Induced (P, False) then
               Span_Parent (P, False);
               Factors.Neighbors (Ends, Rows, P);
               if P = Path_Lengths.Last (Rows (P)) then
                  pragma
                    Assert
                      (Rows (P).Length > 1
                         and then Rows (P).Offset + 1 = Rows (P).Length);
                  pragma
                    Assert
                      (Model.Next_Rotation (Rows (P))
                         = (Rows (P).First, Rows (P).Length, 0));
                  pragma Assert (Rows (P).Offset > 0);
                  pragma
                    Assert
                      (not Model.LE
                             (Text,
                              Rows (P),
                              (Rows (P).First, Rows (P).Length, 0),
                              2 * N));
                  pragma
                    Assert
                      (not Model.LE
                             (Text,
                              Rows (P),
                              Model.Next_Rotation (Rows (P)),
                              2 * N));
                  pragma Assert (False);
               end if;
               pragma Assert (Factors.Next_Pos (Rows, P) = P + 1);
            end if;
            if Special (P) then
               pragma Assert (Rows (P).Length = 1);
               pragma Assert (Path_Lengths.Distance (Rows, Names, P) = 0);
            end if;
            pragma
              Loop_Invariant
                (for all R in 1 .. P =>
                   (if Fixed (R) > 0 then First_Spans (R) = Spans (R)));
            pragma
              Loop_Invariant
                (for all R in 1 .. P =>
                   (if Is_Induced (R, False)
                    then
                      Owner (R) = Slots (Factors.Next_Pos (Rows, R))
                      and then Spans (R)
                               = Spans (Factors.Next_Pos (Rows, R)) + 1));
         end loop;
         pragma Assert (Bank_Parents (Slots, Spans, False));
         for P in 1 .. N loop
            for Q in 1 .. N loop
               if Slots (P) < Slots (Q) then
                  Compare_Slots (Slots, Split, P, Q);
                  if Keys.Token_Equal (Text, Rows (P), Rows (Q), 0)
                    and then Fixed (P) > 0
                  then
                     pragma
                       Assert
                         (Fixed (Q) > 0
                            and then First_Slots (P) < First_Slots (Q));
                     pragma
                       Assert
                         (First_Slots (P) > 0
                            and then First_Slots (P) < First_Slots (Q));
                     pragma Assert (Bank_LE (First_Spans, P, Q, Periodic));
                     pragma
                       Assert
                         (First_Spans (P) = Spans (P)
                            and then First_Spans (Q) = Spans (Q));
                  end if;
               end if;
               Seal_Pair (Slots, Spans, False, Periodic, P, Q);
               pragma
                 Loop_Invariant
                   (for all R in 1 .. Q =>
                      Pair_Rule (Slots, Spans, False, Periodic, P, R));
            end loop;
            pragma
              Loop_Invariant
                (for all T in 1 .. P =>
                   (for all R in 1 .. N =>
                      Pair_Rule (Slots, Spans, False, Periodic, T, R)));
         end loop;
         Solve_Bank (Slots, Spans, False, Periodic);
      end Tail_Bank;

      procedure Read_Order (Table, Slots, Spans : Numbers; Periodic : Boolean)
      with
        Ghost,
        Pre  =>
          Classified
          and then Permutation (Table)
          and then Slot_Array (Table)
          and then Bank_Shapes (Slots, Spans)
          and then Bank_Sorted (Slots, Spans, Periodic)
          and then (for all P in 1 .. N =>
                      Slots (P) in 1 .. N
                      and then Table (Slots (P)) = P
                      and then Spans (P) = Row_Span (P, False))
          and then (if not Periodic
                    then
                      Measured
                      and then (for all L of Names => L <= BWT.Max_Length)),
        Post =>
          (if Periodic
           then Model.Ordered (Text, Rows, Table)
           else LMS_Order (Table, Names));
      procedure Read_Order (Table, Slots, Spans : Numbers; Periodic : Boolean)
      is
         procedure Reflexive (P : Positive)
         with
           Pre  =>
             Classified
             and then P in 1 .. N
             and then Spans'First = 1
             and then Spans'Length = N
             and then Spans (P) <= BWT.Max_Length,
           Post =>
             Keys.Key_LE (Text, Rows (P), Rows (P), Spans (P), Spans (P));
         procedure Reflexive (P : Positive) is
            pragma
              Annotate
                (GNATprove,
                 Unhide_Info,
                 "Expression_Function_Body",
                 Keys.Key_LE);
         begin
            null;
         end Reflexive;
      begin
         for P in 1 .. N loop
            if not Periodic and then Names (P) > 0 then
               Path_Lengths.At_Mark (Rows, Names, P);
               pragma Assert (Spans (P) = Names (P));
            end if;
            Reflexive (P);
            Model.Key_Total (Text, Rows (P), Rows (P));
            pragma
              Loop_Invariant
                (for all Q in 1 .. P =>
                   Slots (Table (Q)) = Q
                   and then Model.Key_LE (Text, Rows (Q), Rows (Q))
                   and then Keys.Key_LE
                              (Text, Rows (Q), Rows (Q), Spans (Q), Spans (Q))
                   and then (if not Periodic and then Names (Q) > 0
                             then Names (Q) = Spans (Q)));
         end loop;
         for I in 1 .. N loop
            for J in I .. N loop
               declare
                  P : constant Positive := Table (I);
                  Q : constant Positive := Table (J);
               begin
                  pragma Assert (Slots (P) = I and then Slots (Q) = J);
                  pragma Assert (Bank_LE (Spans, P, Q, Periodic));
                  pragma
                    Assert
                      (if Periodic
                         then Model.Key_LE (Text, Rows (P), Rows (Q))
                         elsif Names (P) > 0 and then Names (Q) > 0
                         then
                           Keys.Key_LE
                             (Text, Rows (P), Rows (Q), Names (P), Names (Q)));
               end;
               pragma
                 Loop_Invariant
                   (for all K in I .. J =>
                      (if Periodic
                       then
                         Model.Key_LE
                           (Text, Rows (Table (I)), Rows (Table (K)))
                       elsif Names (Table (I)) > 0
                         and then Names (Table (K)) > 0
                       then
                         Keys.Key_LE
                           (Text,
                            Rows (Table (I)),
                            Rows (Table (K)),
                            Names (Table (I)),
                            Names (Table (K)))));
            end loop;
            pragma
              Loop_Invariant
                (for all H in 1 .. I =>
                   (for all K in H .. N =>
                      (if Periodic
                       then
                         Model.Key_LE
                           (Text, Rows (Table (H)), Rows (Table (K)))
                       elsif Names (Table (H)) > 0
                         and then Names (Table (K)) > 0
                       then
                         Keys.Key_LE
                           (Text,
                            Rows (Table (H)),
                            Rows (Table (K)),
                            Names (Table (H)),
                            Names (Table (K))))));
         end loop;
      end Read_Order;

      procedure Induce
      with
        Pre  => Classified and then Placing.Seeded (Text, Names, Bounds, SA),
        Post =>
          Permutation (SA)
          and then (if Seeding.Ordered (Text, Rows, SA'Old)
                    then Model.Ordered (Text, Rows, SA))
          and then (if Measured
                      and then (for all L of Names => L <= BWT.Max_Length)
                    then LMS_Order (SA, Names));

      procedure Induce is
         P            : Natural;
         Initial_Bank : constant Numbers := SA
         with Ghost;
         First_Spans  : constant Numbers := Span_Table (True)
         with Ghost;
         Spans        : constant Numbers := Span_Table (False)
         with Ghost;
      begin
         Induce_L;
         declare
            First_Bank  : constant Numbers := SA
            with Ghost;
            L_Locations : constant Numbers := Loc
            with Ghost;
            Heads       : constant Numbers := Cursor
            with Ghost;
            Fixed       : constant Numbers := Seen
            with Ghost;
            Emitted     : Numbers (1 .. N)
            with Ghost;
            Owner       : Numbers (1 .. N) := (others => 0)
            with Ghost;

            function Reverse_Shapes return Boolean
            is (SA'First = 1
                and then SA'Length = N
                and then Fixed'First = 1
                and then Fixed'Length = N
                and then Text'First = 1
                and then Text'Length = N
                and then Cursor'First = 1
                and then Cursor'Last > Alphabet
                and then Cursor'Last - 1 = Alphabet
                and then (for all V of Text => Symbol'Pos (V) < Alphabet))
            with Ghost;

            function Raw_Scanned
              (A, Done : Numbers; J : Positive) return Boolean
            is (if A (J) in 2 .. N
                  and then not Starts (A (J))
                  and then S_Type (A (J) - 1)
                then Done (A (J) - 1) > 0)
            with
              Ghost,
              Pre =>
                A'First = 1
                and then A'Length = N
                and then Done'First = 1
                and then Done'Length = N
                and then J <= N;

            function Scanned (A, Done : Numbers; J : Positive) return Boolean
            is (Raw_Scanned (A, Done, J))
            with
              Ghost,
              Pre      => Indexed (A) and then Indexed (Done) and then J <= N,
              Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

            procedure Seal_Scanned (A, Done : Numbers; J : Positive)
            with
              Ghost,
              Pre  =>
                Indexed (A)
                and then Indexed (Done)
                and then J <= N
                and then Raw_Scanned (A, Done, J),
              Post => Scanned (A, Done, J);
            procedure Seal_Scanned (A, Done : Numbers; J : Positive) is
               pragma
                 Annotate
                   (GNATprove,
                    Unhide_Info,
                    "Expression_Function_Body",
                    Scanned);
            begin
               null;
            end Seal_Scanned;

            procedure Open_Scanned (A, Done : Numbers; J : Positive)
            with
              Ghost,
              Pre  =>
                Indexed (A)
                and then Indexed (Done)
                and then J <= N
                and then Scanned (A, Done, J),
              Post => Raw_Scanned (A, Done, J);
            procedure Open_Scanned (A, Done : Numbers; J : Positive) is
               pragma
                 Annotate
                   (GNATprove,
                    Unhide_Info,
                    "Expression_Function_Body",
                    Scanned);
            begin
               null;
            end Open_Scanned;

            procedure Extend_Suffix (I : Positive)
            with
              Ghost,
              Pre  =>
                Reverse_Shapes
                and then N <= BWT.Max_Length
                and then I <= N
                and then Scanned (SA, Emitted, I)
                and then (for all J in I + 1 .. N => Scanned (SA, Emitted, J)),
              Post => (for all J in I .. N => Scanned (SA, Emitted, J));
            procedure Extend_Suffix (I : Positive) is
            begin
               null;
            end Extend_Suffix;

            procedure Prove_Head
            with
              Ghost,
              Pre  =>
                Classified
                and then Placing.Seeded (Text, Names, Bounds, Initial_Bank)
                and then Placing.Occupied
                           (Text,
                            Names,
                            Bounds,
                            First_Bank,
                            Heads,
                            Fixed,
                            L_Locations)
                and then Bank_Shapes (L_Locations, First_Spans)
                and then (for all P in 1 .. N =>
                            First_Spans (P) = Row_Span (P, True))
                and then (for all I in 1 .. N =>
                            (if Initial_Bank (I) > 0
                             then First_Bank (I) = Initial_Bank (I)))
                and then (for all P in 1 .. N =>
                            (Fixed (P) > 0)
                            = (not S_Type (P) or else Special (P)))
                and then L_Chronology (Fixed, L_Locations),
              Post =>
                Bank_Sorted (L_Locations, First_Spans, False)
                and then (if Seeding.Ordered (Text, Rows, Initial_Bank)
                          then Bank_Sorted (L_Locations, First_Spans, True));
            procedure Prove_Head is
            begin
               Head_Bank
                 (Initial_Bank,
                  First_Bank,
                  L_Locations,
                  Heads,
                  Fixed,
                  First_Spans,
                  False);
               if Seeding.Ordered (Text, Rows, Initial_Bank) then
                  Head_Bank
                    (Initial_Bank,
                     First_Bank,
                     L_Locations,
                     Heads,
                     Fixed,
                     First_Spans,
                     True);
               end if;
            end Prove_Head;

            procedure Place_Tail (P, Scan : Positive)
            with
              Pre  =>
                Reverse_Shapes
                and then Placing.Buckets (Text, Bounds)
                and then Placing.Tail_State
                           (Text,
                            Names,
                            Bounds,
                            Heads,
                            Fixed,
                            Emitted,
                            Loc,
                            SA,
                            Cursor)
                and then P in Text'Range
                and then Fixed (P) = 0
                and then Emitted (P) = 0
                and then Scan in 1 .. N
                and then Cursor (Symbol'Pos (Text (P)) + 2) <= Scan
                and then S_Chronology (Emitted, Loc, Owner)
                and then SA (Scan) = P + 1
                and then (for all R in 1 .. N =>
                            (if Emitted (R) > 0
                             then
                               Owner (R) in Scan + 1 .. N
                               and then SA (Owner (R)) = R + 1))
                and then (for all J in Scan + 1 .. N =>
                            Scanned (SA, Emitted, J)),
              Post =>
                Placing.Tail_State
                  (Text, Names, Bounds, Heads, Fixed, Emitted, Loc, SA, Cursor)
                and then S_Chronology (Emitted, Loc, Owner)
                and then (for all R in 1 .. N =>
                            (if Emitted (R) > 0
                             then
                               Owner (R) in Scan .. N
                               and then SA (Owner (R)) = R + 1))
                and then (for all R in 1 .. N =>
                            Owner (R)
                            = (if R = P then Scan else Owner'Old (R)))
                and then (for all J in Scan + 1 .. N =>
                            Scanned (SA, Emitted, J))
                and then (for all J in Scan .. N => SA (J) = SA'Old (J))
                and then (for all R in 1 .. N =>
                            (if Emitted'Old (R) > 0 then Emitted (R) > 0))
                and then (for all I in SA'Range =>
                            SA (I)
                            = (if I
                                 = Cursor'Old (Symbol'Pos (Text (P)) + 2) - 1
                               then P
                               else SA'Old (I)))
                and then (for all Q in Text'Range =>
                            Loc (Q)
                            = (if P = Q
                               then Cursor'Old (Symbol'Pos (Text (P)) + 2) - 1
                               else Loc'Old (Q)))
                and then (for all Q in Text'Range =>
                            Emitted (Q)
                            = (if Q = P then 1 else Emitted'Old (Q)));

            procedure Place_Tail (P, Scan : Positive) is
               Old_SA   : constant Numbers := SA
               with Ghost;
               Old_Done : constant Numbers := Emitted
               with Ghost;
               Old_Loc  : constant Numbers := Loc
               with Ghost;
               Old_Tail : constant Numbers := Cursor
               with Ghost;
               C        : constant Positive := Symbol'Pos (Text (P)) + 2;
               procedure Check_Tail with Ghost is
               begin
                  for R in 1 .. N loop
                     pragma
                       Assert
                         (if Emitted (R) > 0
                              and then R /= P
                              and then Text (P) = Text (R)
                            then
                              Old_Done (R) > 0
                              and then Old_Loc (R) >= Old_Tail (C)
                              and then Loc (P) < Loc (R)
                              and then Owner (P) < Owner (R));
                     pragma
                       Assert
                         (if Emitted (R) > 0 and then R /= P
                            then
                              Owner (R) in Scan + 1 .. N
                              and then SA (Owner (R)) = Old_SA (Owner (R)));
                     pragma
                       Loop_Invariant
                         (for all Q in 1 .. R =>
                            (if Emitted (Q) > 0
                             then
                               Owner (Q) in Scan .. N
                               and then SA (Owner (Q)) = Q + 1));
                     pragma
                       Loop_Invariant
                         (for all Q in 1 .. R =>
                            (if Emitted (Q) > 0
                               and then Q /= P
                               and then Text (P) = Text (Q)
                             then
                               Loc (P) < Loc (Q)
                               and then Owner (P) < Owner (Q)));
                  end loop;
                  for J in Scan + 1 .. N loop
                     pragma Assert (SA (J) = Old_SA (J));
                     Open_Scanned (Old_SA, Old_Done, J);
                     Seal_Scanned (SA, Emitted, J);
                     pragma
                       Loop_Invariant
                         (for all K in Scan + 1 .. J =>
                            Scanned (SA, Emitted, K));
                  end loop;
               end Check_Tail;
            begin
               Placing.Read_Tails
                 (Text, Names, Bounds, Heads, Fixed, Emitted, Loc, SA, Cursor);
               Placing.Tail_Room
                 (Text,
                  Names,
                  Bounds,
                  Heads,
                  Fixed,
                  Emitted,
                  Loc,
                  SA,
                  Cursor,
                  P);
               pragma
                 Assert
                   (for all R in 1 .. N =>
                      (if Emitted (R) > 0 and then Text (R) = Text (P)
                       then Loc (R) >= Old_Tail (C)));
               pragma
                 Assert
                   (Placing.Tail_State
                      (Text,
                       Names,
                       Bounds,
                       Heads,
                       Fixed,
                       Emitted,
                       Loc,
                       Old_SA,
                       Old_Tail));
               Cursor (C) := Cursor (C) - 1;
               SA (Cursor (C)) := P;
               Placing.Inserted_Tail
                 (Text,
                  Names,
                  Bounds,
                  Heads,
                  Fixed,
                  Old_SA,
                  Old_Tail,
                  SA,
                  Cursor,
                  Emitted,
                  Loc,
                  P);
               Owner (P) := Scan;
               Check_Tail;
            end Place_Tail;

            procedure Before_S (P, I : Positive)
            with
              Ghost,
              Pre  =>
                Reverse_Shapes
                and then Classified
                and then Placing.Tail_State
                           (Text,
                            Names,
                            Bounds,
                            Heads,
                            Fixed,
                            Emitted,
                            Loc,
                            SA,
                            Cursor)
                and then P in 1 .. N
                and then I in 1 .. N
                and then SA (I) in 1 .. N
                and then not Starts (SA (I))
                and then SA (I) = P + 1
                and then S_Type (P)
                and then (for all R in 1 .. N =>
                            (Fixed (R) > 0)
                            = (not S_Type (R) or else Special (R)))
                and then (for all R in 1 .. N =>
                            (if Emitted (R) > 0
                             then
                               Owner (R) in I + 1 .. N
                               and then SA (Owner (R)) = R + 1)),
              Post =>
                Emitted (P) = 0
                and then Fixed (P) = 0
                and then Cursor (Symbol'Pos (Text (P)) + 2) <= I;

            procedure Before_S (P, I : Positive) is
               use type BWT.Rotation;
               Q : constant Positive := P + 1;
            begin
               Placing.Read_Tails
                 (Text, Names, Bounds, Heads, Fixed, Emitted, Loc, SA, Cursor);
               Factors.Neighbors (Ends, Rows, Q);
               Factors.Neighbors (Ends, Rows, P);
               pragma Assert (Factors.Prev (Rows, Q) = P);
               pragma Assert (Factors.Next_Pos (Rows, P) = Q);
               pragma Assert (not Special (P));
               pragma Assert (Names (Q) = 0);
               if Emitted (P) > 0 then
                  pragma Assert (SA (Owner (P)) = Q);
                  pragma Assert (Loc (Q) = Owner (P) and then Loc (Q) = I);
                  pragma Assert (False);
               end if;
               Model.Adjacent_Order (Text, Rows (P));
               Model.Letter_Zero (Text, Rows (P));
               Model.Letter_Zero (Text, Rows (Q));
               pragma Assert (Text (P) <= Text (Q));
               if Text (P) < Text (Q) then
                  Model.Count_Bounds
                    (Text,
                     Symbol'Pos (Text (P)) + 1,
                     Symbol'Pos (Text (Q)),
                     N);
                  pragma Assert (Bounds (Symbol'Pos (Text (P)) + 2) <= I);
                  pragma
                    Assert (Symbol'Pos (Text (P)) + 1 in 1 .. Bounds'Last - 1);
                  pragma
                    Assert
                      (Cursor (Symbol'Pos (Text (P)) + 2)
                         <= Bounds (Symbol'Pos (Text (P)) + 2));
               else
                  pragma Assert (S_Type (Q) and then not Special (Q));
                  pragma Assert (Emitted (Q) > 0 and then Loc (Q) = I);
                  pragma
                    Assert (Loc (Q) >= Cursor (Symbol'Pos (Text (Q)) + 2));
                  pragma Assert (Text (P) = Text (Q));
               end if;
            end Before_S;

            procedure Complete_S
            with
              Ghost,
              Pre  =>
                Reverse_Shapes
                and then Classified
                and then Placing.Tail_State
                           (Text,
                            Names,
                            Bounds,
                            Heads,
                            Fixed,
                            Emitted,
                            Loc,
                            SA,
                            Cursor)
                and then (for all R in 1 .. N =>
                            (Fixed (R) > 0)
                            = (not S_Type (R) or else Special (R)))
                and then (for all J in 1 .. N => Scanned (SA, Emitted, J)),
              Post =>
                Permutation (SA)
                and then (for all R in 1 .. N =>
                            Fixed (R) > 0 or else Emitted (R) > 0);

            procedure Complete_S is
               use type BWT.Rotation;
            begin
               Placing.Read_Tails
                 (Text, Names, Bounds, Heads, Fixed, Emitted, Loc, SA, Cursor);
               for R in reverse 1 .. N loop
                  if Fixed (R) = 0 then
                     Factors.Neighbors (Ends, Rows, R);
                     declare
                        Q : constant Positive := Factors.Next_Pos (Rows, R);
                     begin
                        if Starts (Q) then
                           pragma Assert (Rows (Q).Offset = 0);
                           pragma Assert (Q = Rows (R).First);
                           pragma Assert (if R = Q then Special (R));
                           pragma Assert (Rows (R).Offset > 0);
                           pragma
                             Assert
                               (not Model.LE
                                      (Text, Rows (R), Rows (Q), 2 * N));
                           pragma Assert (False);
                        end if;
                        pragma Assert (Q = R + 1);
                        pragma Assert (Fixed (Q) > 0 or else Emitted (Q) > 0);
                        pragma Assert (SA (Loc (Q)) = Q);
                        Open_Scanned (SA, Emitted, Loc (Q));
                        pragma Assert (Emitted (R) > 0);
                     end;
                  end if;
                  pragma
                    Loop_Invariant
                      (for all Q in R .. N =>
                         Fixed (Q) > 0 or else Emitted (Q) > 0);
               end loop;
               Placing.Finish_Tails
                 (Text, Names, Bounds, Heads, Fixed, Emitted, Loc, SA, Cursor);
            end Complete_S;
            procedure Certify_Slots
            with
              Ghost,
              Pre  =>
                Classified
                and then Reverse_Shapes
                and then Placing.Tail_State
                           (Text,
                            Names,
                            Bounds,
                            Heads,
                            Fixed,
                            Emitted,
                            Loc,
                            SA,
                            Cursor)
                and then L_Locations'First = 1
                and then L_Locations'Length = N
                and then L_Chronology (Fixed, L_Locations)
                and then (for all R in 1 .. N =>
                            (Fixed (R) > 0)
                            = (not S_Type (R) or else Special (R))
                            and then (Fixed (R) > 0 or else Emitted (R) > 0)
                            and then (if Fixed (R) > 0
                                      then Loc (R) = L_Locations (R))),
              Post =>
                Geometry (Loc, Heads)
                and then (for all R in 1 .. N =>
                            (Emitted (R) > 0) = Is_Induced (R, False)
                            and then Loc (R) in 1 .. N
                            and then SA (Loc (R)) = R);
            procedure Certify_Slots is
            begin
               Placing.Read_Tails
                 (Text, Names, Bounds, Heads, Fixed, Emitted, Loc, SA, Cursor);
               for R in 1 .. N loop
                  pragma
                    Assert
                      (if Emitted (R) > 0
                         then Loc (R) >= Cursor (Symbol'Pos (Text (R)) + 2));
                  pragma
                    Assert
                      (Cursor (Symbol'Pos (Text (R)) + 2)
                         >= Heads (Symbol'Pos (Text (R)) + 1));
                  pragma
                    Loop_Invariant
                      (for all Q in 1 .. R =>
                         (Loc (Q) >= Heads (Symbol'Pos (Text (Q)) + 1))
                         = (S_Type (Q) and then not Special (Q)));
               end loop;
            end Certify_Slots;

            procedure Owner_Slots
            with
              Ghost,
              Pre  =>
                Permutation (SA)
                and then SA'Length = N
                and then (for all P in 1 .. N =>
                            Loc (P) in 1 .. N and then SA (Loc (P)) = P)
                and then (for all R in 1 .. N =>
                            (if Emitted (R) > 0
                             then
                               Owner (R) in 1 .. N
                               and then SA (Owner (R)) = R + 1)),
              Post =>
                (for all R in 1 .. N =>
                   (if Emitted (R) > 0
                    then R < N and then Owner (R) = Loc (R + 1)));
            procedure Owner_Slots is
            begin
               for R in 1 .. N loop
                  if Emitted (R) > 0 then
                     pragma Assert (R + 1 in 1 .. N);
                     pragma Assert (SA (Loc (R + 1)) = SA (Owner (R)));
                     pragma Assert (Loc (R + 1) = Owner (R));
                  end if;
                  pragma
                    Loop_Invariant
                      (for all Q in 1 .. R =>
                         (if Emitted (Q) > 0
                          then Q < N and then Owner (Q) = Loc (Q + 1)));
               end loop;
            end Owner_Slots;

            procedure Finish_Order
            with
              Ghost,
              Pre  =>
                Classified
                and then Permutation (SA)
                and then Slot_Array (SA)
                and then Geometry (Loc, Heads)
                and then Bank_Shapes (Loc, Spans)
                and then Bank_Shapes (L_Locations, First_Spans)
                and then Indexed (Fixed)
                and then Indexed (Emitted)
                and then Indexed (Owner)
                and then (for all P in 1 .. N =>
                            Loc (P) in 1 .. N
                            and then SA (Loc (P)) = P
                            and then First_Spans (P) = Row_Span (P, True)
                            and then Spans (P) = Row_Span (P, False)
                            and then (Fixed (P) > 0)
                                     = (not S_Type (P) or else Special (P))
                            and then (Emitted (P) > 0) = Is_Induced (P, False)
                            and then (if Fixed (P) > 0
                                      then Loc (P) = L_Locations (P))
                            and then (if Emitted (P) > 0
                                      then
                                        P < N
                                        and then Owner (P) = Loc (P + 1)))
                and then S_Chronology (Emitted, Loc, Owner)
                and then Bank_Sorted (L_Locations, First_Spans, False)
                and then Slot_Array (Initial_Bank)
                and then (if Seeding.Ordered (Text, Rows, Initial_Bank)
                          then Bank_Sorted (L_Locations, First_Spans, True)),
              Post =>
                (if Seeding.Ordered (Text, Rows, Initial_Bank)
                 then Model.Ordered (Text, Rows, SA))
                and then (if Measured
                            and then (for all L of Names =>
                                        L <= BWT.Max_Length)
                          then LMS_Order (SA, Names));
            procedure Finish_Order is
            begin
               if Measured and then (for all L of Names => L <= BWT.Max_Length)
               then
                  Tail_Bank
                    (Loc,
                     Heads,
                     Fixed,
                     Emitted,
                     Owner,
                     L_Locations,
                     First_Spans,
                     Spans,
                     False);
                  Read_Order (SA, Loc, Spans, False);
               end if;
               if Seeding.Ordered (Text, Rows, Initial_Bank) then
                  Tail_Bank
                    (Loc,
                     Heads,
                     Fixed,
                     Emitted,
                     Owner,
                     L_Locations,
                     First_Spans,
                     Spans,
                     True);
                  Read_Order (SA, Loc, Spans, True);
               end if;
            end Finish_Order;

         begin
            Prove_Head;
            Cursor := Bounds;
            Placing.Start_Tails
              (Text, Names, Bounds, Heads, Fixed, Loc, SA, Cursor, Emitted);
            for I in reverse 1 .. N loop
               Placing.Read_Tails
                 (Text, Names, Bounds, Heads, Fixed, Emitted, Loc, SA, Cursor);
               P := SA (I);
               if P /= 0 and then not Factor_Start (P) then
                  P := P - 1;
                  if S_Type (P) then
                     Before_S (P, I);
                     Place_Tail (P, I);
                     Placing.Read_Tails
                       (Text,
                        Names,
                        Bounds,
                        Heads,
                        Fixed,
                        Emitted,
                        Loc,
                        SA,
                        Cursor);
                     pragma Assert (SA (I) = P + 1);
                     pragma
                       Assert
                         (for all R in 1 .. N =>
                            (if Emitted (R) > 0
                             then
                               Owner (R) in I .. N
                               and then SA (Owner (R)) = R + 1));
                  end if;
               end if;
               Placing.Read_Tails
                 (Text, Names, Bounds, Heads, Fixed, Emitted, Loc, SA, Cursor);
               Seal_Scanned (SA, Emitted, I);
               Extend_Suffix (I);
               pragma Loop_Invariant (S_Chronology (Emitted, Loc, Owner));
               pragma
                 Loop_Invariant
                   (for all R in 1 .. N =>
                      (if Fixed (R) > 0 then Loc (R) = L_Locations (R)));
               pragma
                 Loop_Invariant
                   (Placing.Tail_State
                      (Text,
                       Names,
                       Bounds,
                       Heads,
                       Fixed,
                       Emitted,
                       Loc,
                       SA,
                       Cursor));
               pragma
                 Loop_Invariant
                   (for all R in 1 .. N =>
                      (if Emitted (R) > 0
                       then
                         Owner (R) in I .. N and then SA (Owner (R)) = R + 1));
               pragma
                 Loop_Invariant
                   (for all J in I .. N => Scanned (SA, Emitted, J));
            end loop;
            Placing.Read_Tails
              (Text, Names, Bounds, Heads, Fixed, Emitted, Loc, SA, Cursor);
            Complete_S;
            Certify_Slots;
            Owner_Slots;
            Finish_Order;

         end;
      end Induce;

      function Mapped (D, E, Pos : Numbers) return Boolean
      is (Number_Cycles.Supported (D)
          and then Factors.Shape (E)
          and then E'Length = D'Length
          and then Pos'First = 1
          and then Pos'Length = D'Length
          and then (for all I in Pos'Range => Pos (I) in Text'Range)
          and then (for all I in 2 .. Pos'Last => Pos (I - 1) < Pos (I))
          and then (for all I in Pos'Range =>
                      (if E (I) > 0
                       then
                         Rows (Pos (I)).Offset = 0
                         and then (for all J in I .. E (I) =>
                                     Rows (Pos (J)).First = Pos (I)))))
      with
        Ghost,
        Pre => Model.Supported (Text) and then Factors.Layout (Rows, N);

      -- Half-open LMS block ends at the next retained position in this
      -- source factor, or at the one-past-end of that factor.
      function Span (Pos : Numbers; I : Positive) return Positive
      is (if I < Pos'Last
            and then Rows (Pos (I + 1)).First = Rows (Pos (I)).First
          then Pos (I + 1) - Pos (I)
          else Rows (Pos (I)).Length - Rows (Pos (I)).Offset)
      with
        Ghost,
        Pre =>
          Model.Supported (Text)
          and then I in Pos'Range
          and then Factors.Layout (Rows, N)
          and then Pos (I) in Text'Range
          and then (if I < Pos'Last
                    then
                      Pos (I + 1) in Text'Range
                      and then Pos (I) < Pos (I + 1));

      function Same_Blocks (D, Pos : Numbers) return Boolean
      is (for all I in D'Range =>
            (for all J in D'Range =>
               (if D (I) = D (J)
                then
                  Span (Pos, I) = Span (Pos, J)
                  and then (for all K in 0 .. Span (Pos, I) - 1 =>
                              Model.Letter (Text, Rows (Pos (I)), K)
                              = Model.Letter (Text, Rows (Pos (J)), K)))))
      with
        Ghost,
        Pre =>
          D'First = 1
          and then Pos'First = 1
          and then D'Length = Pos'Length
          and then Model.Supported (Text)
          and then Factors.Layout (Rows, N)
          and then (for all I in Pos'Range => Pos (I) in Text'Range)
          and then (for all I in 2 .. Pos'Last => Pos (I - 1) < Pos (I));

      function Rank_Order (D, Pos : Numbers) return Boolean
      is (for all I in D'Range =>
            (for all J in D'Range =>
               (if D (I) < D (J)
                then
                  not Model.LE (Text, Rows (Pos (J)), Rows (Pos (I)), 2 * N))))
      with
        Ghost,
        Pre =>
          D'First = 1
          and then Pos'First = 1
          and then D'Length = Pos'Length
          and then Model.Supported (Text)
          and then Factors.Layout (Rows, N)
          and then (for all I in Pos'Range => Pos (I) in Text'Range);

      procedure Tagged_Slices
      with
        Ghost,
        Pre  =>
          Classified
          and then Factors.Layout (Rows, N)
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0
                       then
                         Ends (Rows (P).First) > 0
                         and then Exact_Span
                                    (Names, P, Ends (Rows (P).First)))),
        Post =>
          (for all P in 1 .. N =>
             (if Names (P) > 0
              then Keys.Good_Slice (Text, Rows (P), Names (P))));

      procedure Tagged_Slices is
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Keys.Good_Slice);
         use type BWT.Rotation;
         procedure At_Phase (P, Q : Positive; K : Natural)
         with
           Ghost,
           Pre  =>
             Classified
             and then Factors.Layout (Rows, N)
             and then P in 1 .. N
             and then Q in 1 .. N
             and then Rows (P).Length > 1
             and then K <= Rows (P).Length - Rows (P).Offset
             and then Q
                      = (if Rows (P).Offset + K = Rows (P).Length
                         then Rows (P).First
                         else P + K),
           Post =>
             Keys.Phase (Text, Rows (P), K) = (if S_Type (Q) then 2 else 0);
         procedure At_Phase (P, Q : Positive; K : Natural) is
            R : constant BWT.Rotation := Rows (P);
            procedure Offsets (X : Natural; L : Positive)
            with
              Ghost,
              Pre  => L > 1 and then L <= BWT.Max_Length and then X <= L,
              Post =>
                X mod L = (if X = L then 0 else X)
                and then (X + 1) mod L
                         = (if X = L then 1 elsif X + 1 = L then 0 else X + 1);
            procedure Offsets (X : Natural; L : Positive) is
            begin
               if X = L then
                  pragma Assert ((X + 1) mod L = 1 mod L);
               elsif X + 1 = L then
                  pragma Assert ((X + 1) mod L = 0);
               else
                  pragma Assert (X + 1 < L);
               end if;
            end Offsets;
         begin
            pragma Assert (Q in R.First .. R.First + R.Length - 1);
            pragma
              Assert
                (Rows (Q).First = R.First and then Rows (Q).Length = R.Length);
            Offsets (R.Offset + K, R.Length);
            pragma
              Assert
                (Rows (Q).Offset
                   = (if R.Offset + K = R.Length then 0 else R.Offset + K));
            pragma
              Assert (Keys.Shift (R, K).Offset = (R.Offset + K) mod R.Length);
            pragma
              Assert
                (Keys.Shift (R, K + 1).Offset
                   = (R.Offset + K + 1) mod R.Length);
            pragma Assert (Keys.Shift (R, K) = Rows (Q));
            pragma
              Assert (Keys.Shift (R, K + 1) = Model.Next_Rotation (Rows (Q)));
            Model.Strict_Type (Text, Rows, Q);
            Model.Order_Laws
              (Text, Rows (Q), Model.Next_Rotation (Rows (Q)), 2 * N);
         end At_Phase;
         procedure One_Slice (P : Positive)
         with
           Ghost,
           Pre  =>
             Classified
             and then Factors.Layout (Rows, N)
             and then P in 1 .. N
             and then Names (P) > 0
             and then Ends (Rows (P).First) > 0
             and then Exact_Span (Names, P, Ends (Rows (P).First)),
           Post => Keys.Good_Slice (Text, Rows (P), Names (P));
         procedure One_Slice (P : Positive) is
         begin
            declare
               F    : constant Positive := Rows (P).First;
               Last : constant Positive := Ends (F);
               L    : constant Positive := Names (P);
               Q    : constant Positive :=
                 (if P + L <= Last then P + L else F);
            begin
               pragma Assert (Last = F + Rows (P).Length - 1);
               pragma Assert (Rows (P).Length > 1);
               if P + L = Last + 1 then
                  Factors.Neighbors (Ends, Rows, Last);
                  pragma Assert (Model.Next_Rotation (Rows (Last)) = Rows (F));
                  pragma Assert (not S_Type (Last));
               else
                  pragma Assert (Names (Q) > 0 and then not Starts (Q));
               end if;
               pragma Assert (not S_Type (P + L - 1) and then S_Type (Q));
               At_Phase (P, P + L - 1, L - 1);
               At_Phase (P, Q, L);
               for K in 1 .. L - 1 loop
                  pragma
                    Assert (Names (P + K) = 0 and then not Special (P + K));
                  At_Phase (P, P + K - 1, K - 1);
                  At_Phase (P, P + K, K);
                  pragma
                    Loop_Invariant
                      (for all J in 1 .. K =>
                         (if Keys.Phase (Text, Rows (P), J - 1) = 0
                          then Keys.Phase (Text, Rows (P), J) /= 2));
               end loop;
               pragma Assert (Keys.Good_Slice (Text, Rows (P), L));
            end;
         end One_Slice;
      begin
         for P in 1 .. N loop
            if Names (P) > 0 then
               One_Slice (P);
            end if;
            pragma
              Loop_Invariant
                (for all Q in 1 .. P =>
                   (if Names (Q) > 0
                    then Keys.Good_Slice (Text, Rows (Q), Names (Q))));
         end loop;
      end Tagged_Slices;

      function Seed_Index (P : Positive) return Positive
      with
        Ghost,
        Pre  =>
          SA'First = 1
          and then M <= SA'Length
          and then (for some I in 1 .. M => SA (I) = P),
        Post =>
          Seed_Index'Result in 1 .. M and then SA (Seed_Index'Result) = P;
      function Seed_Index (P : Positive) return Positive is
      begin
         for I in 1 .. M loop
            if SA (I) = P then
               return I;
            end if;
            pragma Loop_Invariant (for all J in 1 .. I => SA (J) /= P);
         end loop;
         pragma Assert (False);
         return 1;
      end Seed_Index;

      procedure Transfer_Ranks (D, Pos : Numbers)
      with
        Ghost,
        Pre  =>
          Restore.Seed_List (Text, SA, Names, M)
          and then Factors.Layout (Rows, N)
          and then D'First = 1
          and then D'Length = M
          and then Pos'First = 1
          and then Pos'Length = M
          and then (for all I in 1 .. M =>
                      Pos (I) in Text'Range
                      and then Names (Pos (I)) > 0
                      and then D (I) = Names (Pos (I)) - 1)
          and then (for all I in 1 .. M =>
                      (for all J in 1 .. M =>
                         (if Names (SA (I)) < Names (SA (J))
                          then
                            not Model.LE
                                  (Text,
                                   Rows (SA (J)),
                                   Rows (SA (I)),
                                   2 * N)))),
        Post => Rank_Order (D, Pos);
      procedure Transfer_Ranks (D, Pos : Numbers) is
      begin
         for I in D'Range loop
            for J in D'Range loop
               if D (I) < D (J) then
                  declare
                     A : constant Positive := Seed_Index (Pos (I));
                     B : constant Positive := Seed_Index (Pos (J));
                  begin
                     pragma Assert (Names (SA (A)) < Names (SA (B)));
                     pragma
                       Assert
                         (not Model.LE
                                (Text, Rows (SA (B)), Rows (SA (A)), 2 * N));
                  end;
               end if;
               pragma
                 Loop_Invariant
                   (for all K in 1 .. J =>
                      (if D (I) < D (K)
                       then
                         not Model.LE
                               (Text, Rows (Pos (K)), Rows (Pos (I)), 2 * N)));
            end loop;
            pragma
              Loop_Invariant
                (for all H in 1 .. I =>
                   (for all K in D'Range =>
                      (if D (H) < D (K)
                       then
                         not Model.LE
                               (Text,
                                Rows (Pos (K)),
                                Rows (Pos (H)),
                                2 * N))));
         end loop;
      end Transfer_Ranks;

      procedure Equal_Names_Expand (D, Pos, Lengths : Numbers)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Factors.Layout (Rows, N)
          and then Lengths'First = 1
          and then Lengths'Length = N
          and then SA'First = 1
          and then SA'Length = N
          and then M <= N
          and then D'First = 1
          and then D'Length = M
          and then Pos'First = 1
          and then Pos'Length = M
          and then (for all I in Pos'Range =>
                      Pos (I) in Text'Range
                      and then Names (Pos (I)) > 0
                      and then D (I) = Names (Pos (I)) - 1)
          and then (for all I in 2 .. M => Pos (I - 1) < Pos (I))
          and then (for all I in Pos'Range =>
                      Lengths (Pos (I)) = Span (Pos, I))
          and then (for all P in Text'Range =>
                      (if Names (P) > 0
                       then
                         Lengths (P) in 1 .. Rows (P).Length - Rows (P).Offset
                         and then (for some I in 1 .. M => SA (I) = P)))
          and then (for all I in 1 .. M =>
                      SA (I) in Text'Range and then Names (SA (I)) > 0)
          and then (for all I in 1 .. M =>
                      (for all J in I .. M =>
                         (if Names (SA (I)) = Names (SA (J))
                          then
                            Namer.Same_Block
                              (Text,
                               SA (I),
                               SA (J),
                               Lengths (SA (I)),
                               Lengths (SA (J)))))),
        Post => Same_Blocks (D, Pos);

      procedure Equal_Names_Expand (D, Pos, Lengths : Numbers) is
         procedure Inside (P : Positive; K : Natural)
         with
           Ghost,
           Pre  =>
             Model.Supported (Text)
             and then Factors.Layout (Rows, N)
             and then P in Text'Range
             and then K < Rows (P).Length - Rows (P).Offset,
           Post => Model.Letter (Text, Rows (P), K) = Text (P + K);
         procedure Inside (P : Positive; K : Natural) is
            pragma
              Annotate
                (GNATprove,
                 Unhide_Info,
                 "Expression_Function_Body",
                 Model.Letter);
         begin
            pragma Assert (Rows (P).Offset + K < Rows (P).Length);
         end Inside;
         procedure Expanded (P, Q, L : Positive)
         with
           Ghost,
           Pre  =>
             Model.Supported (Text)
             and then Factors.Layout (Rows, N)
             and then P in Text'Range
             and then Q in Text'Range
             and then L <= Rows (P).Length - Rows (P).Offset
             and then L <= Rows (Q).Length - Rows (Q).Offset
             and then (for all K in 0 .. L - 1 => Text (P + K) = Text (Q + K)),
           Post =>
             (for all K in 0 .. L - 1 =>
                Model.Letter (Text, Rows (P), K)
                = Model.Letter (Text, Rows (Q), K));
         procedure Expanded (P, Q, L : Positive) is
         begin
            for K in 0 .. L - 1 loop
               Inside (P, K);
               Inside (Q, K);
               pragma Assert (Text (P + K) = Text (Q + K));
               pragma
                 Loop_Invariant
                   (for all T in 0 .. K =>
                      Model.Letter (Text, Rows (P), T)
                      = Model.Letter (Text, Rows (Q), T));
            end loop;
         end Expanded;

      begin
         for I in D'Range loop
            for J in D'Range loop
               if D (I) = D (J) then
                  declare
                     P : constant Positive := Pos (I);
                     Q : constant Positive := Pos (J);
                  begin
                     Namer.Equal_At (Text, Lengths, Names, SA, M, P, Q);
                     Expanded (P, Q, Lengths (P));
                  end;
               end if;
               pragma
                 Loop_Invariant
                   (for all H in 1 .. J =>
                      (if D (I) = D (H)
                       then
                         Span (Pos, I) = Span (Pos, H)
                         and then (for all K in 0 .. Span (Pos, I) - 1 =>
                                     Model.Letter (Text, Rows (Pos (I)), K)
                                     = Model.Letter
                                         (Text, Rows (Pos (H)), K))));
            end loop;
            pragma
              Loop_Invariant
                (for all G in 1 .. I =>
                   (for all H in D'Range =>
                      (if D (G) = D (H)
                       then
                         Span (Pos, G) = Span (Pos, H)
                         and then (for all K in 0 .. Span (Pos, G) - 1 =>
                                     Model.Letter (Text, Rows (Pos (G)), K)
                                     = Model.Letter
                                         (Text, Rows (Pos (H)), K)))));
         end loop;
      end Equal_Names_Expand;

      procedure Expansion_Input (D, E, Pos : Numbers)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Model.Factorization (Text, Rows)
          and then Mapped (D, E, Pos)
          and then Same_Blocks (D, Pos)
          and then Rank_Order (D, Pos),
        Post => Expanding.Compatible (Text, Rows, D, E, Pos);
      procedure Expansion_Input (D, E, Pos : Numbers) is
      begin
         pragma Assert (Expanding.Mapped (Text, Rows, D, E, Pos));
         pragma Assert (Expanding.Equal_Blocks (Text, Rows, D, E, Pos));
         pragma Assert (Expanding.Rank_Order (Text, Rows, D, E, Pos));
      end Expansion_Input;

      procedure Reduction_Lemma (D, E, Pos : Numbers)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Model.Factorization (Text, Rows)
          and then Mapped (D, E, Pos)
          and then Same_Blocks (D, Pos)
          and then Rank_Order (D, Pos),
        Post => Number_Cycles.Factorization (D, Factors.Rows_Of (E));
      procedure Reduction_Lemma (D, E, Pos : Numbers) is
      begin
         Expansion_Input (D, E, Pos);
         Expanding.Reduced_Factors (Text, Rows, D, E, Pos);
      end Reduction_Lemma;

      procedure Reduction_Order (D, E, Pos : Numbers)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Model.Factorization (Text, Rows)
          and then Mapped (D, E, Pos)
          and then Same_Blocks (D, Pos)
          and then Rank_Order (D, Pos),
        Post =>
          (for all I in D'Range =>
             (for all J in D'Range =>
                Number_Cycles.Key_LE
                  (D, Factors.Rows_Of (E) (I), Factors.Rows_Of (E) (J))
                = Model.Key_LE (Text, Rows (Pos (I)), Rows (Pos (J)))));
      procedure Reduction_Order (D, E, Pos : Numbers) is
      begin
         Expansion_Input (D, E, Pos);
         Expanding.Compare_All (Text, Rows, D, E, Pos);
      end Reduction_Order;
      procedure Physical_Measures
      with
        Ghost,
        Pre  =>
          Classified
          and then Factors.Layout (Rows, N)
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0
                       then
                         Ends (Rows (P).First) > 0
                         and then Exact_Span
                                    (Names, P, Ends (Rows (P).First)))),
        Post => Measured;
      procedure Physical_Measures is
      begin
         for P in 1 .. N loop
            if Names (P) > 0 then
               pragma
                 Assert (Ends (Rows (P).First) = Path_Lengths.Last (Rows (P)));
               pragma
                 Assert (Exact_Span (Names, P, Path_Lengths.Last (Rows (P))));
            end if;
            pragma
              Loop_Invariant
                (for all Q in 1 .. P =>
                   (if Names (Q) > 0
                    then Exact_Span (Names, Q, Path_Lengths.Last (Rows (Q)))));
         end loop;
      end Physical_Measures;

      procedure Mapping (D, E, Pos : Numbers)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Factors.Layout (Rows, N)
          and then Number_Cycles.Supported (D)
          and then Factors.Shape (E)
          and then E'Length = D'Length
          and then Pos'First = 1
          and then Pos'Length = D'Length
          and then (for all I in Pos'Range => Pos (I) in Text'Range)
          and then (for all I in 2 .. Pos'Last => Pos (I - 1) < Pos (I))
          and then (for all I in Pos'Range =>
                      (if E (I) > 0
                       then
                         Rows (Pos (I)).Offset = 0
                         and then (for all J in I .. E (I) =>
                                     Rows (Pos (J)).First = Pos (I)))),
        Post => Mapped (D, E, Pos);
      procedure Mapping (D, E, Pos : Numbers) is
      begin
         null;
      end Mapping;

      procedure Reseed
      with
        Pre  =>
          Model.Seed_Input (Text, Names)
          and then Restore.Seed_List (Text, SA, Names, M)
          and then Factors.Shape (Ends)
          and then Ends'Length = N
          and then Factors.Layout (Rows, N)
          and then Restore.In_Order (Text, Rows, SA, M)
          and then Placing.Buckets (Text, Bounds),
        Post =>
          Placing.Seeded (Text, Names, Bounds, SA)
          and then Seeding.Ordered (Text, Rows, SA);
      procedure Reseed is
      begin
         Restore.Symbol_Order (Text, Rows, SA, M);
         pragma
           Assert
             (for all I in 1 .. M =>
                (for all J in I + 1 .. M =>
                   SA (I) /= SA (J) and then Text (SA (I)) <= Text (SA (J))));
         pragma Assert (Seeding.Prefix (Text, Names, SA, M));
         Seeding.Seed (Text, Ends, Names, Bounds, M, SA, Cursor);
      end Reseed;

      procedure Sort_Seeded
      with
        Pre                =>
          N > 0
          and then Classified
          and then Model.Factorization (Text, Rows)
          and then Factors.Layout (Rows, N)
          and then Factors.Shape (Ends)
          and then Ends'Length = N
          and then SA'First = 1
          and then SA'Length = N
          and then M = 0
          and then Alphabet <= BWT.Max_Length
          and then (for all C of Text => Symbol'Pos (C) in 0 .. Alphabet - 1)
          and then Placing.Seeded (Text, Names, Bounds, SA)
          and then Placing.Buckets (Text, Bounds)
          and then Measured
          and then (for all P in 1 .. N => Names (P) <= N - P + 1)
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0 then P < N and then Names (P + 1) = 0))
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0
                       then
                         Ends (Rows (P).First) > 0
                         and then Exact_Span
                                    (Names, P, Ends (Rows (P).First)))),
        Post               => Model.Ordered (Text, Rows, SA),
        Subprogram_Variant => (Decreases => Text'Length, Decreases => 0);
      procedure Sort_Seeded is
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Model.Factorization);
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", Factors.Shape);
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Placing.Buckets);
         pragma
           Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Mapped);
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", Same_Blocks);
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", Rank_Order);
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Number_Cycles.Factorization);
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Number_Cycles.Ordered);
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Restore.In_Order);
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Placing.Seeded);
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", LMS_Order);
         pragma
           Annotate
             (GNATprove,
              Hide_Info,
              "Expression_Function_Body",
              Seeding.Ordered);
      begin
         pragma
           Assert
             (Measured and then (for all L of Names => L <= BWT.Max_Length));
         Induce;

         --  Compact the LMS order. Lengths in Names are replaced with ranks.
         pragma Assert (LMS_Order (SA, Names));
         Compact_LMS;
         Tagged_Slices;
         Lengths := Names;
         Namer.Name_LMS (Text, SA, M, Names, Labels);
         Keys.Name_Order (Text, Rows, SA, Lengths, Names, M);
         if Labels < M then
            declare
               Reduced_Length : constant Natural := M;
               Reduced        : Numbers (1 .. Reduced_Length);
               Reduced_Ends   : Numbers (1 .. Reduced_Length);
               Positions      : Numbers (1 .. Reduced_Length);
               Order          : Numbers (1 .. Reduced_Length);
            begin
               Packing.Original_Heads (Names, Ends, Rows);
               Packing.Count_Seeds (Names, SA, M);
               Packing.Pack
                 (Names, Ends, M, Labels, Reduced, Reduced_Ends, Positions);
               Packing.Mapped_Rows
                 (Names, Ends, Reduced_Ends, Positions, Rows);
               Packing.Block_Extents (Lengths, Names, Ends, Positions, Rows);
               Mapping (Reduced, Reduced_Ends, Positions);
               Equal_Names_Expand (Reduced, Positions, Lengths);
               Transfer_Ranks (Reduced, Positions);
               Reduction_Lemma (Reduced, Reduced_Ends, Positions);
               Reduction_Order (Reduced, Reduced_Ends, Positions);
               Sort_Integers (Reduced, Reduced_Ends, Labels, Order);
               Restore.Lift
                 (Text,
                  Ends,
                  Reduced,
                  Reduced_Ends,
                  Positions,
                  Order,
                  Names,
                  SA);
               pragma Assert (Restore.In_Order (Text, Rows, SA, M));
            end;
         else
            Restore.Unique_Names (Text, Rows, SA, Names, M);
         end if;
         pragma Assert (Restore.In_Order (Text, Rows, SA, M));
         Reseed;
         Induce;
         pragma Assert (for all P of SA => P in 1 .. N);
      end Sort_Seeded;
   begin
      if N = 0 then
         SA := (others => 0);
      else
         Classify;
         Physical_Measures;
         Count_Buckets;
         Seed_Unsorted;
         Sort_Seeded;
      end if;
   end Sort;

   procedure Sort_Numbers is new
     Sort
       (Natural,
        Numbers,
        Number_Cycles,
        Number_Expansion,
        Number_Naming,
        Number_Keys,
        Number_Restoration,
        Number_Placement,
        Number_Seeding);
   procedure Sort_Bytes_Impl is new
     Sort
       (Character,
        String,
        Byte_Cycles,
        Byte_Expansion,
        Byte_Naming,
        Byte_Keys,
        Byte_Restoration,
        Byte_Placement,
        Byte_Seeding);

   procedure Sort_Integers
     (Text : Numbers; Ends : Numbers; Alphabet : Positive; SA : out Numbers) is
   begin
      Sort_Numbers (Text, Ends, Alphabet, SA);
   end Sort_Integers;

   procedure Sort_Marked
     (Text : Numbers; Alphabet : Positive; SA : out Numbers)
   is
      Ends : Numbers (Text'Range) := [others => 0];
   begin
      Ends (1) := Text'Length;
      declare
         Rows : constant BWT.Table := Factors.Rows_Of (Ends)
         with Ghost;
      begin
         Marked.Single_Factor (Text, Rows);
         Sort_Integers (Text, Ends, Alphabet, SA);
         Marked.Marker_First (Text, Rows, SA);
         Marked.Finite_Order (Text, Rows, SA);
      end;
   end Sort_Marked;

   procedure Sort_Bytes (S : String; Ends : Numbers; SA : out Numbers)
   with
     Pre  =>
       BWT.Supported (S)
       and then Factors.Shape (Ends)
       and then Factors.Matches (Ends, BWT.Bijective.Factor_Rotations (S))
       and then SA'First = 1
       and then SA'Length = S'Length,
     Post => Emission.Ordered (S, SA);

   procedure Sort_Bytes (S : String; Ends : Numbers; SA : out Numbers) is
   begin
      Byte_Cycle_Proofs.Factor_Model (S, Ends);
      Sort_Bytes_Impl (S, Ends, 256, SA);
      Byte_Cycle_Proofs.Order_Model (S, Ends, SA);
   end Sort_Bytes;

   function Encode (S : String) return String is
      Ends : constant Numbers := Factors.Ends_Of (S);
      SA   : Numbers (1 .. S'Length);
   begin
      Sort_Bytes (S, Ends, SA);
      return Emission.Finish (S, Ends, SA);
   end Encode;
end BWT_Induced;
