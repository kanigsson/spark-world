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
with BWT_Induced.Selection;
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
     Subprogram_Variant => (Decreases => Text'Length, Decreases => 1);

   --  Ends is zero except at factor starts, where it gives the last index.
   --  Recursive factors are inherited from the original factorization;
   --  they must not be refactorized after naming LMS substrings.
   generic
      type Symbol is (<>);
      type Symbols is array (Positive range <>) of Symbol;
      with package Model is new BWT_Induced.Cycles (Symbol, Symbols)with Ghost;
      with package Placing is new
        BWT_Induced.Placement (Symbol, Symbols, Model)with Ghost;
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
     Subprogram_Variant => (Decreases => Text'Length, Decreases => 0);

   procedure Sort
     (Text : Symbols; Ends : Numbers; Alphabet : Positive; SA : out Numbers)
   is
      N         : constant Natural := Text'Length;
      Rows      : constant BWT.Table := Factors.Rows_Of (Ends)
      with Ghost;
      Starts    : Flags (1 .. N) := (others => False);
      S_Type    : Flags (1 .. N) := (others => False);
      Special   : Flags (1 .. N) := (others => False);
      Bounds    : Numbers (1 .. Alphabet + 1) := (others => 0);
      Cursor    : Numbers (1 .. Alphabet + 1);
      Names     : Numbers (1 .. N) := (others => 0);
      Seen, Loc : Numbers (1 .. N) := (others => 0)
      with Ghost;
      M         : Natural := 0;
      Labels    : Natural := 0;

      function LMS (P : Positive) return Boolean
      is (Starts (P)
          or else (P > 1 and then S_Type (P) and then not S_Type (P - 1)))
      with Pre => P in 1 .. N;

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
            while First <= N loop
               pragma Loop_Invariant (First <= N + 1);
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
                     for P in reverse First .. Last loop
                        if LMS (P) then
                           pragma Assert (P < Last);
                           pragma Assert (not LMS (P + 1));
                           pragma Assert (Names (P + 1) = 0);
                           Names (P) := Next - P;
                           Next := P;
                        end if;
                        pragma Loop_Invariant (Next in P .. Last + 1);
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
                  First := Last + 1;
               end;
            end loop;
         end;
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

      procedure Compact_LMS
      with
        Inline,
        Pre  =>
          Permutation (SA)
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
                         < BWT_Induced.Positions.Inverse (SA'Old) (SA (J))));

      procedure Compact_LMS is
         Original  : constant Numbers := SA
         with Ghost;
         Old_Order : constant Numbers :=
           BWT_Induced.Positions.Inverse (Original)
         with Ghost;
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

      --  Inject singleton factors at their bucket heads, then induce L rows.
      procedure Induce_L
      with
        Inline,
        Pre  => Classified and then Placing.Seeded (Text, Names, Bounds, SA),
        Post =>
          Placing.Occupied (Text, Names, Bounds, SA, Cursor, Seen, Loc)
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
         use type BWT.Rotation;
         Special_Pos : Natural := N;
         P           : Natural;
         Owner       : Numbers (1 .. N) := (others => 0)
         with Ghost;

         procedure Place_Head (P : Positive)
         with
           Inline,
           Pre  =>
             Placing.Occupied (Text, Names, Bounds, SA, Cursor, Seen, Loc)
             and then P in 1 .. N
             and then Names (P) = 0
             and then Seen (P) = 0,
           Post =>
             Placing.Occupied (Text, Names, Bounds, SA, Cursor, Seen, Loc)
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

         procedure Place_Head (P : Positive) is
            Old_SA     : constant Numbers := SA
            with Ghost;
            Old_Cursor : constant Numbers := Cursor
            with Ghost;
            C          : constant Positive := Symbol'Pos (Text (P)) + 1;
         begin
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
             and then (for all Q in 1 .. N =>
                         (if Seen (Q) > 0 and then not S_Type (Q)
                          then
                            Owner (Q) in 1 .. I - 1
                            and then SA (Owner (Q))
                                     = Factors.Next_Pos (Rows, Q))),
           Post =>
             Seen (P) = 0
             and then Names (P) = 0
             and then Cursor (Symbol'Pos (Text (P)) + 1) > I;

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
         end Before_L;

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
               Place_Head (P);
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
         Cursor := Bounds;
         Placing.Start (Text, Names, Bounds, SA, Cursor, Seen, Loc);
         pragma Assert (Cursor = Bounds);
         pragma
           Assert
             (for all C in 1 .. Alphabet =>
                Model.Count_Marked (Text, Seen, C - 1, N) = 0);
         Skip_Special;
         for I in 1 .. N loop
            Place_Specials (I);
            pragma
              Assert
                (for all J in 1 .. I - 1 =>
                   (if SA (J) > 0
                      and then not S_Type (Factors.Prev (Rows, SA (J)))
                    then Seen (Factors.Prev (Rows, SA (J))) > 0));
            P := SA (I);
            if P /= 0 then
               declare
                  Q : constant Positive := P
                  with Ghost;
               begin
                  Factors.Neighbors (Ends, Rows, Q);
                  P := (if Starts (P) then Ends (P) else P - 1);
                  if not S_Type (P) then
                     Factors.Neighbors (Ends, Rows, P);
                     pragma Assert (Factors.Next_Pos (Rows, P) = Q);
                     Before_L (P, I);
                     Place_Head (P);
                     pragma Assert (SA (I) = Q);
                     pragma
                       Assert
                         (for all J in 1 .. I - 1 =>
                            (if SA (J) > 0
                               and then not S_Type
                                              (Factors.Prev (Rows, SA (J)))
                             then Seen (Factors.Prev (Rows, SA (J))) > 0));
                     Owner (P) := I;
                     pragma
                       Assert
                         (for all R in 1 .. N =>
                            (if Seen (R) > 0 and then not S_Type (R)
                             then
                               Owner (R) in 1 .. I
                               and then SA (Owner (R))
                                        = Factors.Next_Pos (Rows, R)));
                  end if;
               end;
            end if;
            pragma
              Assert
                (if SA (I) > 0
                     and then not S_Type (Factors.Prev (Rows, SA (I)))
                   then Seen (Factors.Prev (Rows, SA (I))) > 0);
            pragma
              Loop_Invariant
                (Placing.Occupied
                   (Text, Names, Bounds, SA, Cursor, Seen, Loc));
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
         Complete_L;
         Placing.Coverage (Text, Names, Bounds, SA, Cursor, Seen, Loc);
      end Induce_L;

      --  Scan from the right, preserving every installed source to the
      --  right of the insertion point. Old seed copies are never S sources:
      --  an LMS seed has an L predecessor. Owner records the processed source
      --  of each inserted S row, excluding duplicate insertion.
      procedure Induce_S
      with
        Inline,
        Pre  =>
          Classified
          and then Placing.Occupied
                     (Text, Names, Bounds, SA, Cursor, Seen, Loc)
          and then (for all P in 1 .. N =>
                      (Seen (P) > 0) = (not S_Type (P) or else Special (P))),
        Post => Permutation (SA);

      procedure Induce_S is
         use type BWT.Rotation;
         Split : constant Numbers (Bounds'Range) := Cursor
         with Ghost;
         Base  : constant Numbers (1 .. N) := Seen
         with Ghost;
         Fresh : Numbers (1 .. N) := (others => 0)
         with Ghost;
         Owner : Numbers (1 .. N) := (others => 0)
         with Ghost;
         P     : Natural;

         function Base_Kind return Boolean
         is (for all Q in 1 .. N =>
               (Base (Q) > 0) = (not S_Type (Q) or else Special (Q)))
         with Ghost;

         function State return Boolean
         is (Placing.Tail_State
               (Text,
                Names,
                Bounds,
                Split,
                Base,
                SA,
                Cursor,
                Seen,
                Loc,
                Fresh))
         with Ghost;

         procedure Place_Tail (P, Scan : Positive)
         with
           Inline,
           Pre  =>
             State
             and then Factors.Layout (Rows, N)
             and then P in 1 .. N
             and then Seen (P) = 0
             and then Scan in 1 .. N
             and then Cursor (Symbol'Pos (Text (P)) + 2) <= Scan
             and then (for all J in Scan + 1 .. N =>
                         (if Fresh (J) > 0
                            and then not Starts (SA (J))
                            and then S_Type (Factors.Prev (Rows, SA (J)))
                          then Seen (Factors.Prev (Rows, SA (J))) > 0)),
           Post =>
             State
             and then (for all I in SA'Range =>
                         SA (I)
                         = (if I = Cursor'Old (Symbol'Pos (Text (P)) + 2) - 1
                            then P
                            else SA'Old (I)))
             and then (for all C in Cursor'Range =>
                         Cursor (C)
                         = Cursor'Old (C)
                           - Boolean'Pos (C = Symbol'Pos (Text (P)) + 2))
             and then (for all Q in Seen'Range =>
                         Seen (Q) = (if Q = P then 1 else Seen'Old (Q)))
             and then (for all Q in Loc'Range =>
                         Loc (Q)
                         = (if Q = P
                            then Cursor'Old (Symbol'Pos (Text (P)) + 2) - 1
                            else Loc'Old (Q)))
             and then (for all I in Fresh'Range =>
                         Fresh (I)
                         = (if I = Cursor'Old (Symbol'Pos (Text (P)) + 2) - 1
                            then 1
                            else Fresh'Old (I)))
             and then (for all J in Scan .. N =>
                         SA (J) = SA'Old (J)
                         and then Fresh (J) = Fresh'Old (J))
             and then (for all Q in Seen'Range =>
                         (if Seen'Old (Q) > 0 then Seen (Q) > 0))
             and then (for all J in Scan + 1 .. N =>
                         (if Fresh (J) > 0
                            and then not Starts (SA (J))
                            and then S_Type (Factors.Prev (Rows, SA (J)))
                          then Seen (Factors.Prev (Rows, SA (J))) > 0));

         procedure Place_Tail (P, Scan : Positive) is
            Old_SA     : constant Numbers := SA
            with Ghost;
            Old_Cursor : constant Numbers := Cursor
            with Ghost;
            C          : constant Positive := Symbol'Pos (Text (P)) + 2;
         begin
            Placing.Free_Tail
              (Text,
               Names,
               Bounds,
               Split,
               Base,
               SA,
               Cursor,
               Seen,
               Loc,
               Fresh,
               P);
            Cursor (C) := Cursor (C) - 1;
            SA (Cursor (C)) := P;
            Placing.Inserted_Tail
              (Text,
               Names,
               Bounds,
               Split,
               Base,
               Old_SA,
               Old_Cursor,
               SA,
               Cursor,
               Seen,
               Loc,
               Fresh,
               P);
         end Place_Tail;

         procedure Before_S (P, I : Positive)
         with
           Ghost,
           Pre  =>
             Classified
             and then Base_Kind
             and then State
             and then P in 1 .. N
             and then I in 1 .. N
             and then S_Type (P)
             and then SA (I) in 1 .. N
             and then not Starts (SA (I))
             and then P = SA (I) - 1
             and then (for all Q in 1 .. N =>
                         (if Seen (Q) > 0 and then Base (Q) = 0
                          then
                            Owner (Q) in I + 1 .. N
                            and then Fresh (Owner (Q)) = 1
                            and then SA (Owner (Q))
                                     = Factors.Next_Pos (Rows, Q))),
           Post =>
             Seen (P) = 0
             and then Base (P) = 0
             and then Fresh (I) = 1
             and then Cursor (Symbol'Pos (Text (P)) + 2) <= I
             and then Factors.Next_Pos (Rows, P) = SA (I);

         procedure Before_S (P, I : Positive) is
            Q : constant Positive := SA (I);
         begin
            Factors.Neighbors (Ends, Rows, Q);
            Factors.Neighbors (Ends, Rows, P);
            pragma Assert (Factors.Next_Pos (Rows, P) = Q);
            pragma Assert (not Special (P));
            pragma Assert (Base (P) = 0);
            if Fresh (I) = 0 then
               pragma Assert (Names (Q) > 0 and then LMS (Q));
               pragma Assert (False);
            end if;
            pragma Assert (Loc (Q) = I);
            if Seen (P) > 0 then
               pragma Assert (Loc (Q) = Owner (P));
               pragma Assert (False);
            end if;
            Model.Adjacent_Order (Text, Rows (P));
            Model.Letter_Zero (Text, Rows (P));
            Model.Letter_Zero (Text, Rows (Q));
            pragma Assert (Text (P) <= Text (Q));
            if Text (P) < Text (Q) then
               Model.Count_Bounds
                 (Text, Symbol'Pos (Text (P)) + 1, Symbol'Pos (Text (Q)), N);
               pragma Assert (Bounds (Symbol'Pos (Text (P)) + 2) <= I);
            else
               pragma Assert (S_Type (Q) and then not Special (Q));
               pragma Assert (Base (Q) = 0);
               pragma Assert (Cursor (Symbol'Pos (Text (Q)) + 2) <= I);
            end if;
         end Before_S;

         procedure Complete_S
         with
           Ghost,
           Pre  =>
             Classified
             and then Base_Kind
             and then State
             and then (for all J in 1 .. N =>
                         (if Fresh (J) > 0
                            and then not Starts (SA (J))
                            and then S_Type (Factors.Prev (Rows, SA (J)))
                          then Seen (Factors.Prev (Rows, SA (J))) > 0)),
           Post => Permutation (SA);

         procedure Complete_S is
         begin
            for Q in reverse 1 .. N loop
               if Base (Q) = 0 then
                  Factors.Neighbors (Ends, Rows, Q);
                  pragma Assert (S_Type (Q) and then not Special (Q));
                  pragma Assert (Rows (Q).Offset + 1 < Rows (Q).Length);
                  pragma Assert (Factors.Next_Pos (Rows, Q) = Q + 1);
                  pragma Assert (not Starts (Q + 1));
                  pragma Assert (Seen (Q + 1) > 0);
                  pragma
                    Assert
                      (Fresh (Loc (Q + 1)) = 1
                         and then SA (Loc (Q + 1)) = Q + 1);
                  pragma Assert (Seen (Q) > 0);
               end if;
               pragma Loop_Invariant (for all R in Q .. N => Seen (R) > 0);
            end loop;
            Placing.Finish_Tail
              (Text, Names, Bounds, Split, Base, SA, Cursor, Seen, Loc, Fresh);
         end Complete_S;
      begin
         Cursor := Bounds;
         Placing.Start_Tail
           (Text, Names, Bounds, Split, Base, SA, Cursor, Loc, Fresh);
         pragma Assert (Seen = Base);
         for I in reverse 1 .. N loop
            P := SA (I);
            if P /= 0 and then not Starts (P) then
               declare
                  Q : constant Positive := P
                  with Ghost;
               begin
                  Factors.Neighbors (Ends, Rows, Q);
                  P := P - 1;
                  if S_Type (P) then
                     Before_S (P, I);
                     pragma
                       Assert
                         (for all J in I + 1 .. N =>
                            (if Fresh (J) > 0
                               and then not Starts (SA (J))
                               and then S_Type (Factors.Prev (Rows, SA (J)))
                             then Seen (Factors.Prev (Rows, SA (J))) > 0));
                     Place_Tail (P, I);
                     pragma Assert (SA (I) = Q and then Fresh (I) = 1);
                     pragma
                       Assert
                         (for all J in I + 1 .. N =>
                            (if Fresh (J) > 0
                               and then not Starts (SA (J))
                               and then S_Type (Factors.Prev (Rows, SA (J)))
                             then Seen (Factors.Prev (Rows, SA (J))) > 0));
                     Owner (P) := I;
                     pragma
                       Assert
                         (for all R in 1 .. N =>
                            (if Seen (R) > 0 and then Base (R) = 0
                             then
                               Owner (R) in I .. N
                               and then Fresh (Owner (R)) = 1
                               and then SA (Owner (R))
                                        = Factors.Next_Pos (Rows, R)));
                  end if;
               end;
            end if;
            pragma
              Assert
                (if Fresh (I) > 0
                     and then not Starts (SA (I))
                     and then S_Type (Factors.Prev (Rows, SA (I)))
                   then Seen (Factors.Prev (Rows, SA (I))) > 0);
            pragma Loop_Invariant (State);
            pragma
              Loop_Invariant
                (for all R in 1 .. N =>
                   (if Seen (R) > 0 and then Base (R) = 0
                    then
                      Owner (R) in I .. N
                      and then Fresh (Owner (R)) = 1
                      and then SA (Owner (R)) = Factors.Next_Pos (Rows, R)));
            pragma
              Loop_Invariant
                (for all J in I .. N =>
                   (if Fresh (J) > 0
                      and then not Starts (SA (J))
                      and then S_Type (Factors.Prev (Rows, SA (J)))
                    then Seen (Factors.Prev (Rows, SA (J))) > 0));
         end loop;
         Complete_S;
      end Induce_S;

      procedure Induce
      with
        Inline,
        Pre  => Classified and then Placing.Seeded (Text, Names, Bounds, SA),
        Post => Permutation (SA);

      procedure Induce is
      begin
         Induce_L;
         Induce_S;
      end Induce;
      function Same_Block (Lengths : Numbers; P, Q : Positive) return Boolean
      is (Lengths (P) = Lengths (Q)
          and then (for all J in 0 .. Lengths (P) - 1 =>
                      Text (P + J) = Text (Q + J)))
      with
        Ghost,
        Pre      =>
          Model.Supported (Text)
          and then Lengths'First = 1
          and then Lengths'Length = N
          and then P in 1 .. N
          and then Q in 1 .. N
          and then (for all R in 1 .. N => Lengths (R) <= N - R + 1),
        Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

      procedure Block_Transitive (Lengths : Numbers; P, Q, R : Positive)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Lengths'First = 1
          and then Lengths'Length = N
          and then P in 1 .. N
          and then Q in 1 .. N
          and then R in 1 .. N
          and then (for all K in 1 .. N => Lengths (K) <= N - K + 1)
          and then Same_Block (Lengths, P, Q)
          and then Same_Block (Lengths, Q, R),
        Post => Same_Block (Lengths, P, R);

      procedure Block_Transitive (Lengths : Numbers; P, Q, R : Positive) is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Block);
      begin
         null;
      end Block_Transitive;

      function Equal_Blocks (P, Q, Length : Positive) return Boolean
      with
        Inline,
        Pre  =>
          Model.Supported (Text)
          and then P in 1 .. N
          and then Q in 1 .. N
          and then Length <= N - P + 1
          and then Length <= N - Q + 1,
        Post =>
          Equal_Blocks'Result
          = (for all J in 0 .. Length - 1 => Text (P + J) = Text (Q + J));

      function Equal_Blocks (P, Q, Length : Positive) return Boolean is
      begin
         for J in 0 .. Length - 1 loop
            if Text (P + J) /= Text (Q + J) then
               return False;
            end if;
            pragma
              Loop_Invariant
                (for all K in 0 .. J => Text (P + K) = Text (Q + K));
         end loop;
         return True;
      end Equal_Blocks;

      procedure Common_Block (Lengths : Numbers; P, Q, R : Positive)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Lengths'First = 1
          and then Lengths'Length = N
          and then P in 1 .. N
          and then Q in 1 .. N
          and then R in 1 .. N
          and then (for all K in 1 .. N => Lengths (K) <= N - K + 1)
          and then Same_Block (Lengths, P, R)
          and then Same_Block (Lengths, Q, R),
        Post => Same_Block (Lengths, P, Q);
      procedure Common_Block (Lengths : Numbers; P, Q, R : Positive) is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Block);
      begin
         null;
      end Common_Block;

      procedure Equal_Groups (Lengths, Reps : Numbers; Count : Natural)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Lengths'First = 1
          and then Lengths'Length = N
          and then (for all K in 1 .. N => Lengths (K) <= N - K + 1)
          and then SA'First = 1
          and then SA'Length = N
          and then Count <= N
          and then (for all J in 1 .. Count =>
                      SA (J) in 1 .. N
                      and then Names (SA (J)) in Reps'Range
                      and then Reps (Names (SA (J))) in 1 .. N
                      and then Same_Block
                                 (Lengths, SA (J), Reps (Names (SA (J))))),
        Post =>
          (for all I in 1 .. Count =>
             (for all J in 1 .. Count =>
                (if Names (SA (I)) = Names (SA (J))
                 then Same_Block (Lengths, SA (I), SA (J)))));
      procedure Equal_Groups (Lengths, Reps : Numbers; Count : Natural) is
      begin
         for I in 1 .. Count loop
            for J in 1 .. Count loop
               if Names (SA (I)) = Names (SA (J)) then
                  Common_Block
                    (Lengths, SA (I), SA (J), Reps (Names (SA (I))));
               end if;
               pragma
                 Loop_Invariant
                   (for all K in 1 .. J =>
                      (if Names (SA (I)) = Names (SA (K))
                       then Same_Block (Lengths, SA (I), SA (K))));
            end loop;
            pragma
              Loop_Invariant
                (for all H in 1 .. I =>
                   (for all J in 1 .. Count =>
                      (if Names (SA (H)) = Names (SA (J))
                       then Same_Block (Lengths, SA (H), SA (J)))));
         end loop;
      end Equal_Groups;

      procedure Block_Equal (Lengths : Numbers; P, Q : Positive)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Lengths'First = 1
          and then Lengths'Length = N
          and then P in 1 .. N
          and then Q in 1 .. N
          and then (for all K in 1 .. N => Lengths (K) <= N - K + 1)
          and then Lengths (P) = Lengths (Q)
          and then (for all J in 0 .. Lengths (P) - 1 =>
                      Text (P + J) = Text (Q + J)),
        Post => Same_Block (Lengths, P, Q);
      procedure Block_Equal (Lengths : Numbers; P, Q : Positive) is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Block);
      begin
         null;
      end Block_Equal;

      --  Compare the current block with the representative of the previous
      --  name, then transfer that result to the preceding compacted row.
      procedure Block_Compared
        (Lengths : Numbers; P, Q : Positive; Different : Boolean)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Lengths'First = 1
          and then Lengths'Length = N
          and then P in 1 .. N
          and then Q in 1 .. N
          and then (for all K in 1 .. N => Lengths (K) <= N - K + 1)
          and then Different
                   = (Lengths (P) /= Lengths (Q)
                      or else not (for all J in 0 .. Lengths (P) - 1 =>
                                     Text (P + J) = Text (Q + J))),
        Post => Different = not Same_Block (Lengths, P, Q);
      procedure Block_Compared
        (Lengths : Numbers; P, Q : Positive; Different : Boolean)
      is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", Same_Block);
      begin
         null;
      end Block_Compared;

      procedure Group_Comparison (Lengths : Numbers; P, Q, R : Positive)
      with
        Ghost,
        Pre  =>
          Model.Supported (Text)
          and then Lengths'First = 1
          and then Lengths'Length = N
          and then P in 1 .. N
          and then Q in 1 .. N
          and then R in 1 .. N
          and then (for all K in 1 .. N => Lengths (K) <= N - K + 1)
          and then Same_Block (Lengths, Q, R),
        Post => Same_Block (Lengths, P, Q) = Same_Block (Lengths, P, R);
      procedure Group_Comparison (Lengths : Numbers; P, Q, R : Positive) is
      begin
         if Same_Block (Lengths, P, R) then
            Common_Block (Lengths, P, Q, R);
         elsif Same_Block (Lengths, P, Q) then
            Block_Transitive (Lengths, P, Q, R);
            pragma Assert (False);
         end if;
      end Group_Comparison;

      procedure Name_LMS
      with
        Inline,
        Pre  =>
          Model.Supported (Text)
          and then SA'First = 1
          and then SA'Length = N
          and then M <= N / 2
          and then Labels = 0
          and then (for all P in 1 .. N => Names (P) <= N - P + 1)
          and then (for all I in 1 .. M =>
                      SA (I) in 1 .. N and then Names (SA (I)) > 0)
          and then (for all I in 1 .. M =>
                      (for all J in I + 1 .. M => SA (I) /= SA (J)))
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0
                       then (for some I in 1 .. M => SA (I) = P))),
        Post =>
          Labels <= M
          and then (if M > 0
                    then
                      Labels > 0
                      and then Names (SA (1)) = 1
                      and then Names (SA (M)) = Labels)
          and then (for all I in 2 .. M =>
                      Names (SA (I))
                      = Names (SA (I - 1))
                        + Boolean'Pos
                            (not Same_Block (Names'Old, SA (I), SA (I - 1))))
          and then (for all P in 1 .. N =>
                      (Names (P) > 0) = (Names'Old (P) > 0)
                      and then Names (P) <= Labels)
          and then (for all I in 1 .. M =>
                      (for all J in I .. M =>
                         Names (SA (I)) <= Names (SA (J))))
          and then (for all I in 1 .. M =>
                      (for all J in 1 .. M =>
                         (if Names (SA (I)) = Names (SA (J))
                          then Same_Block (Names'Old, SA (I), SA (J)))));

      procedure Name_LMS is
         Lengths         : constant Numbers (1 .. N) := Names
         with Ghost;
         Reps            : Numbers (1 .. N) := (others => 0)
         with Ghost;
         Previous        : Natural := 0;
         Previous_Length : Natural := 0;
         Different       : Boolean;
      begin
         for I in 1 .. M loop
            pragma Loop_Invariant (Labels <= I - 1);
            pragma
              Loop_Invariant
                (if I > 1
                   then
                     Names (SA (1)) = 1 and then Names (SA (I - 1)) = Labels);
            pragma
              Loop_Invariant
                (for all J in 2 .. I - 1 =>
                   Names (SA (J))
                   = Names (SA (J - 1))
                     + Boolean'Pos
                         (not Same_Block (Lengths, SA (J), SA (J - 1))));
            pragma
              Loop_Invariant
                (if I = 1
                   then Previous = 0 and then Previous_Length = 0
                   else
                     Previous in 1 .. N
                     and then Previous_Length = Lengths (Previous)
                     and then Previous_Length > 0
                     and then Labels > 0);
            pragma
              Loop_Invariant
                (for all P in 1 .. N =>
                   (Names (P) > 0) = (Lengths (P) > 0)
                   and then (if (for all J in 1 .. I - 1 => SA (J) /= P)
                             then Names (P) = Lengths (P)));
            pragma
              Loop_Invariant
                (for all J in 1 .. I - 1 => Names (SA (J)) in 1 .. Labels);
            pragma
              Loop_Invariant
                (for all J in 1 .. I - 1 =>
                   (for all K in J .. I - 1 =>
                      Names (SA (J)) <= Names (SA (K))));
            pragma
              Loop_Invariant (for all K in 1 .. Labels => Reps (K) in 1 .. N);
            pragma
              Loop_Invariant (if Labels > 0 then Previous = Reps (Labels));
            pragma
              Loop_Invariant
                (for all J in 1 .. I - 1 =>
                   Same_Block (Lengths, SA (J), Reps (Names (SA (J)))));
            declare
               P         : constant Positive := SA (I);
               Length    : constant Positive := Names (P);
               Old_Label : constant Natural := Labels
               with Ghost;
            begin
               pragma Assert (Length = Lengths (P));
               Different := Length /= Previous_Length;
               if not Different then
                  Different := not Equal_Blocks (P, Previous, Length);
               end if;
               if I > 1 then
                  Block_Compared (Lengths, P, Previous, Different);
                  Group_Comparison (Lengths, P, SA (I - 1), Previous);
               end if;
               pragma
                 Assert
                   (if I > 1
                      then
                        Different = not Same_Block (Lengths, P, SA (I - 1)));
               if Different then
                  Labels := Labels + 1;
                  Reps (Labels) := P;
                  Block_Equal (Lengths, P, P);
                  Previous := P;
                  Previous_Length := Length;
               else
                  Block_Equal (Lengths, P, Previous);
               end if;
               pragma Assert (for all J in 1 .. I - 1 => SA (J) /= P);
               pragma
                 Assert (for all J in 1 .. I - 1 => Names (SA (J)) <= Labels);
               pragma Assert (Same_Block (Lengths, P, Reps (Labels)));
               pragma
                 Assert
                   (for all J in 1 .. I - 1 =>
                      Same_Block (Lengths, SA (J), Reps (Names (SA (J)))));
               pragma Assert (Labels = Old_Label + Boolean'Pos (Different));
               Names (P) := Labels;
               pragma
                 Assert
                   (if I = 1
                      then Names (SA (1)) = 1
                      else
                        Names (SA (I))
                        = Names (SA (I - 1))
                          + Boolean'Pos
                              (not Same_Block (Lengths, SA (I), SA (I - 1))));
            end;
         end loop;
         Equal_Groups (Lengths, Reps, M);
      end Name_LMS;
      procedure Build_Reduced (Reduced, Reduced_Ends, Positions : out Numbers)
      with
        Inline,
        Relaxed_Initialization => (Reduced, Positions),
        Pre                    =>
          Model.Supported (Text)
          and then M in 1 .. N / 2
          and then Labels in 1 .. M
          and then (for all P in 1 .. N => Names (P) <= Labels)
          and then Selection.Count (Names, N) = M
          and then Reduced'First = 1
          and then Reduced'Length = M
          and then Reduced_Ends'First = 1
          and then Reduced_Ends'Length = M
          and then Positions'First = 1
          and then Positions'Length = M,
        Post                   =>
          Reduced'Initialized
          and then Positions'Initialized
          and then Factors.Shape (Reduced_Ends)
          and then (for all I in 1 .. M =>
                      Positions (I) in 1 .. N
                      and then Names (Positions (I)) > 0
                      and then Reduced (I) = Names (Positions (I)) - 1
                      and then Reduced (I) < Labels
                      and then Selection.Count (Names, Positions (I)) = I
                      and then (Reduced_Ends (I) > 0)
                               = (I = 1 or else Starts (Positions (I))))
          and then (for all I in 1 .. M =>
                      (for all J in I + 1 .. M =>
                         Positions (I) < Positions (J)))
          and then (for all P in 1 .. N =>
                      (if Names (P) > 0
                       then
                         Selection.Count (Names, P) in 1 .. M
                         and then Positions (Selection.Count (Names, P)) = P));

      procedure Build_Reduced (Reduced, Reduced_Ends, Positions : out Numbers)
      is
         Out_Pos      : Natural := 0;
         Factor_Start : Positive := 1;
      begin
         Reduced_Ends := (others => 0);
         for P in 1 .. N loop
            pragma Loop_Invariant (Out_Pos <= M);
            pragma Loop_Invariant (Out_Pos = Selection.Count (Names, P - 1));
            pragma Loop_Invariant (Factor_Start <= Out_Pos + 1);
            pragma
              Loop_Invariant (if Out_Pos > 0 then Factor_Start <= Out_Pos);
            pragma
              Loop_Invariant
                (Factors.Open_Partition (Reduced_Ends, Factor_Start));
            pragma
              Loop_Invariant
                (for all I in 1 .. Out_Pos =>
                   Reduced (I)'Initialized
                   and then Positions (I)'Initialized
                   and then Positions (I) in 1 .. P - 1
                   and then Names (Positions (I)) > 0
                   and then Reduced (I) = Names (Positions (I)) - 1
                   and then Reduced (I) < Labels
                   and then Selection.Count (Names, Positions (I)) = I
                   and then (Reduced_Ends (I) > 0)
                            = (I /= Factor_Start
                               and then (I = 1
                                         or else Starts (Positions (I)))));
            pragma
              Loop_Invariant
                (if Out_Pos > 0
                   then
                     Factor_Start = 1
                     or else Starts (Positions (Factor_Start)));
            pragma
              Loop_Invariant
                (for all Q in 1 .. P - 1 =>
                   (if Names (Q) > 0
                    then
                      Selection.Count (Names, Q) in 1 .. Out_Pos
                      and then Positions
                                 (Selection.Count (Names, Q))'Initialized
                      and then Positions (Selection.Count (Names, Q)) = Q));
            if Names (P) /= 0 then
               Selection.Monotone (Names, P, N);
               pragma Assert (Out_Pos < M);
               if Starts (P) then
                  if Out_Pos /= 0 then
                     declare
                        Before : constant Numbers := Reduced_Ends
                        with Ghost;
                     begin
                        Reduced_Ends (Factor_Start) := Out_Pos;
                        Factors.Close_Partition
                          (Before, Reduced_Ends, Factor_Start, Out_Pos);
                     end;
                  end if;
                  Factor_Start := Out_Pos + 1;
               end if;
               Out_Pos := Out_Pos + 1;
               Positions (Out_Pos) := P;
               Reduced (Out_Pos) := Names (P) - 1;
            end if;
         end loop;
         pragma Assert (Out_Pos = M);
         pragma Assert (Reduced'Initialized and then Positions'Initialized);
         Selection.Ordered_Ordinals (Positions, Names);
         declare
            Before : constant Numbers := Reduced_Ends
            with Ghost;
         begin
            Reduced_Ends (Factor_Start) := M;
            Factors.Close_Partition (Before, Reduced_Ends, Factor_Start, M);
         end;
      end Build_Reduced;
   begin
      if N = 0 then
         SA := (others => 0);
         return;
      end if;
      Classify;
      Count_Buckets;
      Seed_Unsorted;
      Induce;

      --  Compact the LMS order. Lengths in Names are replaced with ranks.
      Compact_LMS;
      Name_LMS;
      Selection.Prefix_Count (SA, Names, M);
      pragma Assert (if M > 0 then Labels in 1 .. M);
      if Labels < M then
         declare
            Reduced_Length : constant Natural := M;
            Reduced        : Numbers (1 .. Reduced_Length);
            Reduced_Ends   : Numbers (1 .. Reduced_Length);
            Positions      : Numbers (1 .. Reduced_Length);
            Order          : Numbers (1 .. Reduced_Length);
         begin
            Build_Reduced (Reduced, Reduced_Ends, Positions);
            Sort_Integers (Reduced, Reduced_Ends, Labels, Order);
            for I in 1 .. M loop
               SA (I) := Positions (Order (I));
               pragma
                 Loop_Invariant
                   (for all J in 1 .. I => SA (J) = Positions (Order (J)));
            end loop;
            Selection.Reordered (SA, Names, Order, Positions);
         end;
      end if;
      for I in M + 1 .. N loop
         SA (I) := 0;
      end loop;
      Cursor := Bounds;
      for I in reverse 1 .. M loop
         declare
            P : constant Positive := SA (I);
         begin
            SA (I) := 0;
            Cursor (Symbol'Pos (Text (P)) + 2) :=
              Cursor (Symbol'Pos (Text (P)) + 2) - 1;
            SA (Cursor (Symbol'Pos (Text (P)) + 2)) := P;
         end;
      end loop;
      Induce;
      pragma Assert (for all P of SA => P in 1 .. N);
   end Sort;

   procedure Sort_Numbers is new
     Sort (Natural, Numbers, Number_Cycles, Number_Placement);
   procedure Sort_Bytes_Impl is new
     Sort (Character, String, Byte_Cycles, Byte_Placement);

   procedure Sort_Integers
     (Text : Numbers; Ends : Numbers; Alphabet : Positive; SA : out Numbers) is
   begin
      Sort_Numbers (Text, Ends, Alphabet, SA);
   end Sort_Integers;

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
