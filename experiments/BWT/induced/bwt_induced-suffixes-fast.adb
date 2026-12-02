with BWT_Induced.Suffixes.Fast.Finite;
with BWT_Induced.Suffixes.Fast.Order;
with BWT_Induced.Suffixes.Fast.Induction;
with BWT_Induced.Suffixes.Fast.Tags;
with BWT_Induced.Suffixes.Fast.Restore_Model;
with BWT_Induced.Suffixes.Fast.Rounds;
with BWT_Induced.Suffixes.Fast.Prefixes;
with BWT_Induced.Suffixes.Fast.Names;
with BWT_Induced.Suffixes.Fast.Groups;
with BWT_Induced.Suffixes.Fast.Classification;

package body BWT_Induced.Suffixes.Fast
  with SPARK_Mode
is
   use Finite;
   type Short_Symbol is range 0 .. 65535 with Size => 16;
   type Short_Text is array (Positive range <>) of Short_Symbol;
   package Number_Data is new Classification (Integer, Slots);
   package Byte_Data is new Classification (Character, String);
   package Short_Data is new Classification (Short_Symbol, Short_Text);

   procedure Sort_Names (T : Slots; K : Positive; SA : out Slots)
   with
     Always_Terminates,
     Pre                =>
       Number_Data.Admissible (T, K)
       and then SA'First = 1
       and then SA'Length = T'Length,
     Post               => Sorted (Number_Data.Keys (T), SA),
     Subprogram_Variant => (Decreases => T'Length, Decreases => 2);

   --  Double the known prefixes only in groups which still contain ties.
   --  Each group's rank is its last slot, so singleton groups can disappear
   --  from the work list without changing the ranks of any other groups.
   procedure Refine (Pos : Slots; Index : out Slots; Ordered : in out Slots)
   with
     Always_Terminates,
     Relaxed_Initialization => Index,
     Pre                    =>
       Index'First = 1
       and then Index'Last >= 0
       and then Names.Tagged_Seeds (Pos, Ordered, Index'Last),
     Post                   =>
       Names.Mapped_Sorted
         (Names.Initial_Text (Pos, Ordered'Old, Index'Last),
          Pos,
          Ordered,
          Index'Last)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", Prefixes.Ranked);
      Text            : constant Numbers :=
        Names.Initial_Text (Pos, Ordered, Index'Last)
      with Ghost;
      M               : constant Natural := Pos'Length;
      A, Rank         : Slots (1 .. M);
      Key             : Slots (1 .. M)
      with Relaxed_Initialization;
      Open, Following : Groups.Group_List (1 .. M / 2)
      with Relaxed_Initialization;
      Count           : Natural := 0;
      Span            : Positive := 1;
   begin
      Names.Index_Seeds (Pos, Index);
      Names.Initial_Groups (Pos, Ordered, Index, A, Rank, Open, Count);
      Rounds.Initial (Pos, Ordered, A, Rank, Index'Last, Open, Count);
      loop
         pragma Loop_Invariant (Rounds.Active (A, Rank, Open, Count));
         pragma Loop_Invariant (Prefixes.Ranked (Text, Rank, Span));
         pragma Loop_Variant (Increases => Span);
         exit when Count = 0;
         declare
            Before : constant Slots := Rank
            with Ghost;
         begin
            Rounds.Ties_Short (Text, A, Rank, Open, Count, Span);
            Rounds.Step (A, Rank, Open, Count, Span, Key, Following);
            Rounds.Extend (Text, Before, Rank, Span);
         end;
         Span := Span * 2;
      end loop;
      Rounds.Done (Text, A, Rank, Open, Span);
      for I in 1 .. M loop
         Ordered (I) := Pos (A (I));
         pragma
           Loop_Invariant (for all J in 1 .. I => Ordered (J) = Pos (A (J)));
      end loop;
      Names.Map_Order (Text, Pos, A, Ordered, Index'Last);
   end Refine;

   generic
      type Symbol is (<>);
      type Symbols is array (Positive range <>) of Symbol;
      with package Data is new Classification (Symbol, Symbols);
   package Alphabet_Sort is
      use Data;
      procedure Sort (T : Symbols; K : Positive; SA : out Slots)
      with
        Always_Terminates,
        Pre                    =>
          Admissible (T, K)
          and then SA'First = 1
          and then SA'Length = T'Length,
        Relaxed_Initialization => SA,
        Post                   =>
          SA'Initialized and then Sorted (Keys (T), SA),
        Subprogram_Variant     => (Decreases => T'Length, Decreases => 1);

      procedure Documents
        (S : String; Stops : Boundaries; Docs : Natural; T : out Symbols)
      with
        Relaxed_Initialization => T,
        Pre                    =>
          Supported (S, Stops)
          and then Stops'Length = S'Length
          and then Docs = Ends_Through (Stops, Stops'Length)
          and then Symbol'Pos (Symbol'First) <= 0
          and then Symbol'Pos (Symbol'Last) >= Docs + 255
          and then T'First = 1
          and then T'Length = S'Length,
        Post                   =>
          T'Initialized
          and then Admissible (T, Docs + 256)
          and then (for all I in S'Range =>
                      Symbol'Pos (T (I)) + 1 = Compact (S, Stops, Docs, I));
   end Alphabet_Sort;

   package body Alphabet_Sort is
      procedure Documents
        (S : String; Stops : Boundaries; Docs : Natural; T : out Symbols)
      is
         D : Natural := 0;
      begin
         for I in S'Range loop
            Count_Order (Stops, I, Stops'Length);
            if Stops (I) then
               T (I) := Symbol'Val (D);
               D := D + 1;
            else
               T (I) := Symbol'Val (Docs + Character'Pos (S (I)));
            end if;
            pragma Loop_Invariant (D = Ends_Through (Stops, I));
            pragma
              Loop_Invariant
                (for all J in 1 .. I =>
                   T (J)'Initialized
                   and then Symbol'Pos (T (J)) in 0 .. Docs + 255
                   and then Symbol'Pos (T (J)) + 1
                            = Compact (S, Stops, Docs, J));
         end loop;
      end Documents;
      procedure Sort (T : Symbols; K : Positive; SA : out Slots) is
         N          : constant Natural := T'Length;
         subtype Alphabet is Natural range 0 .. K - 1;
         subtype Buckets is Bins (Alphabet);
         Hist       : Histogram (Alphabet);
         Head, Tail : Buckets;
         M          : Natural := 0;
         function Code (P : Positive) return Natural
         is (Symbol'Pos (T (P)))
         with Inline, Pre => P in T'Range, Post => Code'Result in Alphabet;

         procedure Order_LMS (Pos : Slots; SA : out Slots)
         with
           Always_Terminates,
           Pre                    =>
             Admissible (T, K)
             and then N >= 2
             and then M in 1 .. N / 2
             and then Pos'Length = M
             and then Landmarks (Keys (T), Pos)
             and then SA'First = 1
             and then SA'Last = N
             and then Exact_Counts (Keys (T), Hist)
             and then (for all C in Alphabet =>
                         Tail (C) = Through (Keys (T), 1, C + 1)),
           Relaxed_Initialization => SA,
           Post                   =>
             SA'Initialized and then Order.Seeded (Keys (T), SA),
           Subprogram_Variant     => (Decreases => T'Length, Decreases => 0)
         is
            First                          : constant Positive := Pos (1);
            subtype Queue_Cursors is Cursors (Alphabet, Boolean);
            Write, End_At, Stamp           : Queue_Cursors;
            Seed_End                       : Buckets;
            Left_Total, Right_Total, Group : Natural := 0;
            Right_Base                     : Natural;

            function Mark (P : Positive; New_Group : Boolean) return Integer
            is (if New_Group then -P else P)
            with Inline;
         begin
            Trim (T, First, Hist);
            Open_Queues
              (T,
               First,
               Hist,
               Write,
               End_At,
               Seed_End,
               Left_Total,
               Right_Total);
            Right_Base := Natural'Max (M, Left_Total);
            pragma Assert (Seeds (Keys (T), First + 1) = M - 1);
            pragma Assert (Right_Base + Right_Total <= N);
            Place_Seeds (T, Pos, Seed_End, SA);
            for C in Alphabet loop
               if Hist (C) (False, True) > 0 then
                  SA (Seed_End (C) + 1) := -SA (Seed_End (C) + 1);
               end if;
               Write (C, False) := Write (C, False) + Right_Base;
               End_At (C, False) := End_At (C, False) + Right_Base;
            end loop;
            Stamp := [others => [others => 0]];
            declare
               C : constant Natural := Code (N);
               L : constant Boolean := T (N - 1) >= T (N);
            begin
               SA (Write (C, L)) := -N;
               Write (C, L) := Write (C, L) + 1;
            end;
            for I in 1 .. Left_Total loop
               declare
                  V     : constant Integer := SA (I);
                  P     : constant Positive := abs V - 1;
                  C     : constant Natural := Code (P);
                  L     : constant Boolean := T (P - 1) >= T (P);
                  Value : Integer;
               begin
                  Group := Group + Boolean'Pos (V < 0);
                  Value := Mark (P, Stamp (C, L) /= Group);
                  Stamp (C, L) := Group;
                  SA (Write (C, L)) := Value;
                  Write (C, L) := Write (C, L) + 1;
               end;
            end loop;
            --  The reverse scan reads the last member of each class first.
            for C in Alphabet loop
               declare
                  End_Group : Boolean := True;
               begin
                  for I in reverse
                    Write (C, False)
                    - Hist (C) (True, False)
                    .. Write (C, False) - 1
                  loop
                     declare
                        V : constant Integer := SA (I);
                     begin
                        SA (I) := Mark (abs V, End_Group);
                        End_Group := V < 0;
                     end;
                  end loop;
               end;
            end loop;
            declare
               Ordered : Slots (Pos'Range);
               Names   : Slots (1 .. N / 2)
               with Relaxed_Initialization;
               Classes : Natural := 0;
            begin
               for I in reverse Right_Base + 1 .. Right_Base + Right_Total loop
                  declare
                     V     : constant Integer := SA (I);
                     P     : constant Positive := abs V - 1;
                     C     : constant Natural := Code (P);
                     LMS   : constant Boolean := T (P - 1) > T (P);
                     Value : Integer;
                  begin
                     Group := Group + Boolean'Pos (V < 0);
                     Value := Mark (P, Stamp (C, LMS) /= Group);
                     Stamp (C, LMS) := Group;
                     SA (End_At (C, LMS)) := Value;
                     End_At (C, LMS) := End_At (C, LMS) - 1;
                  end;
               end loop;
               for I in Ordered'Range loop
                  declare
                     V : constant Integer := SA (I);
                  begin
                     Names (abs V / 2) := Classes;
                     Classes := Classes + Boolean'Pos (V < 0);
                     Ordered (I) := V;
                  end;
               end loop;
               if Classes = M then
                  for V of Ordered loop
                     V := abs V;
                  end loop;
               elsif Classes >= M / 3 then
                  Refine (Pos, Names, Ordered);
               else
                  declare
                     Reduced : constant Slots :=
                       [for I in Pos'Range => Names (Pos (I) / 2)];
                  begin
                     Sort_Names (Reduced, Classes, SA (1 .. M));
                     for I in Ordered'Range loop
                        Ordered (I) := Pos (SA (I));
                     end loop;
                  end;
               end if;
               declare
                  Begin_Seed : Positive := 1;
                  Fill       : Positive := 1;
               begin
                  for C in Alphabet loop
                     declare
                        Count      : constant Natural :=
                          Hist (C) (False, True)
                          + Boolean'Pos (C = Code (First));
                        First_Slot : constant Positive := Tail (C) - Count + 1;
                     begin
                        if Count > 0 then
                           SA (Fill .. First_Slot - 1) := [others => 0];
                           SA (First_Slot .. Tail (C)) :=
                             Ordered (Begin_Seed .. Begin_Seed + Count - 1);
                           Begin_Seed := Begin_Seed + Count;
                           Fill := Tail (C) + 1;
                        end if;
                     end;
                  end loop;
                  SA (Fill .. N) := [others => 0];
               end;
            end;
         end Order_LMS;

         procedure Restore (SA : in out Slots)
         with
           Always_Terminates,
           Pre  =>
             Admissible (T, K)
             and then N >= 2
             and then Order.Seeded (Keys (T), SA)
             and then (for all C in Alphabet =>
                         Head (C) = Through (Keys (T), 1, C) + 1
                         and then Tail (C) = Through (Keys (T), 1, C + 1)),
           Post => Induction.At_Ranks (Keys (T), SA)
         is
            package Proof renames Restore_Model;
            W : constant Proof.Witness := Proof.Model (Keys (T), SA)
            with Ghost;
         begin
            Proof.Start (Keys (T), W, SA, Head);
            declare
               Old_SA   : constant Slots := SA
               with Ghost;
               Old_Head : constant Buckets := Head
               with Ghost;
               C        : constant Natural := Code (N);
            begin
               Proof.Prepare (Keys (T), W, SA, Head, True, 0);
               pragma Assert (Keys (T) (N) = C + 1);
               SA (Head (C)) := Tags.Store (N, T (N - 1) < T (N));
               Head (C) := Head (C) + 1;
               Proof.Advance
                 (Keys (T), W, Old_SA, SA, Old_Head, Head, True, 0);
            end;
            for I in SA'Range loop
               pragma
                 Loop_Invariant
                   (Proof.In_State (Keys (T), W, SA, Head, True, I));
               declare
                  Old_SA   : constant Slots := SA
                  with Ghost;
                  Old_Head : constant Buckets := Head
                  with Ghost;
                  V        : constant Integer := SA (I);
               begin
                  Proof.Prepare (Keys (T), W, SA, Head, True, I);
                  SA (I) := Tags.Toggle (V);
                  if V in 2 .. Tags.Flag - 1 then
                     declare
                        P : constant Positive := V - 1;
                        C : constant Natural := Code (P);
                     begin
                        pragma
                          Assert
                            (P = Proof.Emit (Keys (T), W, True, I)
                               and then Keys (T) (P) = C + 1);
                        SA (Head (C)) :=
                          Tags.Store (P, T (Positive'Max (1, P - 1)) < T (P));
                        Head (C) := Head (C) + 1;
                     end;
                  end if;
                  Proof.Advance
                    (Keys (T), W, Old_SA, SA, Old_Head, Head, True, I);
               end;
            end loop;
            Proof.Turn (Keys (T), W, SA, Head, Tail);
            for I in reverse SA'Range loop
               pragma
                 Loop_Invariant
                   (Proof.In_State (Keys (T), W, SA, Tail, False, I));
               declare
                  Old_SA   : constant Slots := SA
                  with Ghost;
                  Old_Tail : constant Buckets := Tail
                  with Ghost;
                  V        : constant Integer := SA (I);
               begin
                  Proof.Prepare (Keys (T), W, SA, Tail, False, I);
                  SA (I) := Tags.Payload (V);
                  if V in 2 .. Tags.Flag - 1 then
                     declare
                        P : constant Positive := V - 1;
                        C : constant Natural := Code (P);
                     begin
                        pragma
                          Assert
                            (P = Proof.Emit (Keys (T), W, False, I)
                               and then Keys (T) (P) = C + 1);
                        SA (Tail (C)) :=
                          Tags.Store (P, T (Positive'Max (1, P - 1)) > T (P));
                        Tail (C) := Tail (C) - 1;
                     end;
                  end if;
                  Proof.Advance
                    (Keys (T), W, Old_SA, SA, Old_Tail, Tail, False, I);
               end;
            end loop;
            Proof.Finish (Keys (T), W, SA, Tail);
         end Restore;
      begin
         if N <= 1 then
            SA := [others => 1];
            return;
         end if;
         Scan (T, K, Hist, SA, M);
         Bucket_Bounds (T, Hist, Head, Tail);
         if M > 0 then
            declare
               Size : constant Natural := M;
               Pos  : constant Slots (1 .. Size) := SA (N - M + 1 .. N);
            begin
               pragma Assert (Landmarks (Keys (T), Pos));
               BWT_Induced.Suffixes.Fast.Names.Landmark_Spacing
                 (Keys (T), Pos);
               Order_LMS (Pos, SA);
            end;
         else
            SA := [others => 0];
         end if;
         pragma Assert (Order.Seeded (Keys (T), SA));
         Restore (SA);
         Induction.Complete_Order (Keys (T), SA);
      end Sort;
   end Alphabet_Sort;
   package Integers is new Alphabet_Sort (Integer, Slots, Number_Data);
   package Bytes is new Alphabet_Sort (Character, String, Byte_Data);
   package Shorts is new Alphabet_Sort (Short_Symbol, Short_Text, Short_Data);

   procedure Sort_Names (T : Slots; K : Positive; SA : out Slots) is
   begin
      Integers.Sort (T, K, SA);
   end Sort_Names;

   function Construct (S : String; Stops : Boundaries) return Positions is
      SA   : Slots (S'Range);
      Docs : Natural := 0;
      Text : Numbers (S'Range)
      with Ghost;
   begin
      if Stops'Length = 0 then
         Bytes.Sort (S, 256, SA);
         Text := Byte_Data.Keys (S);
      else
         for I in Stops'Range loop
            Docs := Docs + Boolean'Pos (Stops (I));
            pragma Loop_Invariant (Docs = Ends_Through (Stops, I));
         end loop;
         if Docs <= 65536 - 256 then
            declare
               T : Short_Text (S'Range);
            begin
               Shorts.Documents (S, Stops, Docs, T);
               Shorts.Sort (T, Docs + 256, SA);
               Text := Short_Data.Keys (T);
            end;
         else
            declare
               T : Slots (S'Range);
            begin
               Integers.Documents (S, Stops, Docs, T);
               Integers.Sort (T, Docs + 256, SA);
               Text := Number_Data.Keys (T);
            end;
         end if;
      end if;
      declare
         Result : constant Positions := [for I in SA'Range => SA (I)];
      begin
         Decode (S, Stops, Docs, Text, SA, Result);
         return Result;
      end;
   end Construct;
end BWT_Induced.Suffixes.Fast;
