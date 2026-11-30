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
     Subprogram_Variant => (Decreases => Text'Length, Decreases => 1);

   --  Ends is zero except at factor starts, where it gives the last index.
   --  Recursive factors are inherited from the original factorization;
   --  they must not be refactorized after naming LMS substrings.
   generic
      type Symbol is (<>);
      type Symbols is array (Positive range <>) of Symbol;
      with package Model is new BWT_Induced.Cycles (Symbol, Symbols)with Ghost;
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
      N       : constant Natural := Text'Length;
      Rows    : constant BWT.Table := Factors.Rows_Of (Ends)
      with Ghost;
      Starts  : Flags (1 .. N) := (others => False);
      S_Type  : Flags (1 .. N) := (others => False);
      Special : Flags (1 .. N) := (others => False);
      Bounds  : Numbers (1 .. Alphabet + 1) := (others => 0);
      Cursor  : Numbers (1 .. Alphabet + 1);
      Names   : Numbers (1 .. N) := (others => 0);
      M       : Natural := 0;
      Labels  : Natural := 0;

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
                       then SA (Model.Seed_Slot (Text, Names, P)) = P));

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

      --  Inject constant factors when the scan reaches their bucket head.
      --  This also handles length-one factors at every recursion depth.
      procedure Induce is
         Special_Pos : Natural := N;
         P           : Natural;
      begin
         Cursor := Bounds;
         while Special_Pos > 0 and then not Special (Special_Pos) loop
            pragma Loop_Invariant (Special_Pos <= N);
            pragma Loop_Variant (Decreases => Special_Pos);
            Special_Pos := Special_Pos - 1;
         end loop;
         for I in 1 .. N loop
            pragma Loop_Invariant (Special_Pos <= N);
            pragma
              Loop_Invariant (if Special_Pos > 0 then Special (Special_Pos));
            while Special_Pos > 0
              and then Cursor (Symbol'Pos (Text (Special_Pos)) + 1) = I
            loop
               pragma Loop_Invariant (Special_Pos <= N);
               pragma
                 Loop_Invariant
                   (if Special_Pos > 0 then Special (Special_Pos));
               pragma Loop_Variant (Decreases => Special_Pos);
               P := Ends (Special_Pos);
               SA (Cursor (Symbol'Pos (Text (P)) + 1)) := P;
               Cursor (Symbol'Pos (Text (P)) + 1) :=
                 Cursor (Symbol'Pos (Text (P)) + 1) + 1;
               Special_Pos := Special_Pos - 1;
               while Special_Pos > 0 and then not Special (Special_Pos) loop
                  pragma Loop_Invariant (Special_Pos <= N);
                  pragma
                    Loop_Invariant (Special_Pos <= Special_Pos'Loop_Entry);
                  pragma Loop_Variant (Decreases => Special_Pos);
                  Special_Pos := Special_Pos - 1;
               end loop;
            end loop;
            P := SA (I);
            if P /= 0 then
               P := (if Starts (P) then Ends (P) else P - 1);
               if not S_Type (P) then
                  SA (Cursor (Symbol'Pos (Text (P)) + 1)) := P;
                  Cursor (Symbol'Pos (Text (P)) + 1) :=
                    Cursor (Symbol'Pos (Text (P)) + 1) + 1;
               end if;
            end if;
         end loop;
         Cursor := Bounds;
         for I in reverse 1 .. N loop
            P := SA (I);
            if P /= 0 and then not Starts (P) then
               P := P - 1;
               if S_Type (P) then
                  Cursor (Symbol'Pos (Text (P)) + 2) :=
                    Cursor (Symbol'Pos (Text (P)) + 2) - 1;
                  SA (Cursor (Symbol'Pos (Text (P)) + 2)) := P;
               end if;
            end if;
         end loop;
      end Induce;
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
      declare
         Previous        : Natural := 0;
         Previous_Length : Natural := 0;
         Different       : Boolean;
      begin
         for I in 1 .. M loop
            declare
               P      : constant Positive := SA (I);
               Length : constant Positive := Names (P);
            begin
               Different := Length /= Previous_Length;
               if not Different then
                  for J in 0 .. Length - 1 loop
                     if Text (P + J) /= Text (Previous + J) then
                        Different := True;
                        exit;
                     end if;
                  end loop;
               end if;
               if Different then
                  Labels := Labels + 1;
                  Previous := P;
                  Previous_Length := Length;
               end if;
               Names (P) := Labels;
            end;
         end loop;
      end;
      pragma Assert (if M > 0 then Labels in 1 .. M);
      if Labels < M then
         declare
            Reduced_Length : constant Natural := M;
            Reduced        : Numbers (1 .. Reduced_Length);
            Reduced_Ends   : Numbers (1 .. Reduced_Length) := (others => 0);
            Positions      : Numbers (1 .. Reduced_Length);
            Order          : Numbers (1 .. Reduced_Length);
            Out_Pos        : Natural := 0;
            Factor_Start   : Positive := 1;
         begin
            for P in 1 .. N loop
               if Names (P) /= 0 then
                  if Starts (P) then
                     if Out_Pos /= 0 then
                        Reduced_Ends (Factor_Start) := Out_Pos;
                     end if;
                     Factor_Start := Out_Pos + 1;
                  end if;
                  Out_Pos := Out_Pos + 1;
                  Positions (Out_Pos) := P;
                  Reduced (Out_Pos) := Names (P) - 1;
               end if;
            end loop;
            pragma Assert (Out_Pos = M);
            Reduced_Ends (Factor_Start) := M;
            Sort_Integers (Reduced, Reduced_Ends, Labels, Order);
            for I in 1 .. M loop
               SA (I) := Positions (Order (I));
            end loop;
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

   procedure Sort_Numbers is new Sort (Natural, Numbers, Number_Cycles);
   procedure Sort_Bytes_Impl is new Sort (Character, String, Byte_Cycles);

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
