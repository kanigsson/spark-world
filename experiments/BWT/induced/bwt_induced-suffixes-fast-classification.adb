package body BWT_Induced.Suffixes.Fast.Classification
  with SPARK_Mode
is
   use Finite;

   procedure Tally
     (T       : Symbols;
      P       : Positive;
      C       : Natural;
      L, Prev : Boolean;
      Hist    : in out Histogram)
   with
     Inline,
     Pre  =>
       Hist'First = 0
       and then Hist'Last in 0 .. BWT.Max_Length - 1
       and then Admissible (T, Hist'Last + 1)
       and then P in 2 .. T'Last
       and then C = Symbol'Pos (T (P))
       and then L = L_Type (Keys (T), P)
       and then Prev = L_Type (Keys (T), P - 1)
       and then Exact_Counts (Keys (T), Hist, P + 1),
     Post => Exact_Counts (Keys (T), Hist, P)
   is
   begin
      Hist (C) (L, Prev) := Hist (C) (L, Prev) + 1;
   end Tally;

   procedure Scan
     (T    : Symbols;
      K    : Positive;
      Hist : out Histogram;
      SA   : out Slots;
      M    : out Natural)
   is
      Text  : constant Numbers := Keys (T)
      with Ghost;
      N     : constant Positive := T'Length;
      Cur_L : Boolean := True;
   begin
      M := 0;
      Hist := [others => [others => [others => 0]]];
      for P in reverse 2 .. N loop
         pragma Loop_Invariant (Cur_L = L_Type (Text, P));
         pragma Loop_Invariant (M = Seeds (Text, P + 1));
         pragma Loop_Invariant (Exact_Counts (Text, Hist, P + 1));
         pragma
           Loop_Invariant
             (for all I in N - M + 1 .. N =>
                SA (I)'Initialized
                and then SA (I) in P + 1 .. N
                and then Seed (Text, SA (I))
                and then Seeds (Text, SA (I) + 1) = N - I);
         pragma
           Loop_Invariant
             (for all I in N - M + 1 .. N - 1 => SA (I) + 1 < SA (I + 1));
         pragma
           Loop_Invariant
             (for all Q in P + 1 .. N =>
                (if Seed (Text, Q)
                 then
                   SA (N - Seeds (Text, Q + 1))'Initialized
                   and then SA (N - Seeds (Text, Q + 1)) = Q
                   and then Seeds (Text, Q + 1) < M));
         declare
            C      : constant Natural := Symbol'Pos (T (P));
            Prev_L : constant Boolean :=
              Symbol'Pos (T (P - 1)) + Boolean'Pos (Cur_L) > C;
         begin
            pragma Assert (Prev_L = L_Type (Text, P - 1));
            if Prev_L and then not Cur_L then
               pragma Assert (if P < N then not Seed (Text, P + 1));
               pragma Assert (for all I in N - M + 1 .. N => SA (I) > P + 1);
            end if;
            Tally (T, P, C, Cur_L, Prev_L, Hist);
            SA (N - M) := P;
            M := M + Boolean'Pos (Prev_L and not Cur_L);
            Cur_L := Prev_L;
         end;
      end loop;
   end Scan;
   --  The queues start immediately after the first LMS position.
   procedure Trim (T : Symbols; First : Positive; Hist : in out Histogram) is
      Text   : constant Numbers := Keys (T)
      with Ghost;
      Last_L : Boolean := False;
   begin
      for P in reverse 2 .. First loop
         pragma Loop_Invariant (Last_L = L_Type (Text, P));
         pragma
           Loop_Invariant
             (for all C in Hist'Range =>
                (for all L in Boolean =>
                   (for all Prev in Boolean =>
                      Hist (C) (L, Prev) + Occ (Text, P + 1, C + 1, L, Prev)
                      = Occ (Text, 2, C + 1, L, Prev)
                        + Occ (Text, First + 1, C + 1, L, Prev))));
         declare
            C      : constant Natural := Symbol'Pos (T (P));
            Prev_L : constant Boolean :=
              Symbol'Pos (T (P - 1)) + Boolean'Pos (Last_L) > C;
         begin
            pragma Assert (Prev_L = L_Type (Text, P - 1));
            Count_Suffix (Text, 2, P, C + 1, Last_L, Prev_L);
            Hist (C) (Last_L, Prev_L) := Hist (C) (Last_L, Prev_L) - 1;
            Last_L := Prev_L;
         end;
      end loop;
   end Trim;

   procedure Bucket_Bounds
     (T : Symbols; Hist : Histogram; Head, Tail : out Bins)
   is
      Text  : constant Numbers := Keys (T)
      with Ghost;
      Total : Natural := 0;
   begin
      for C in Hist'Range loop
         pragma Loop_Invariant (Total = Through (Text, 1, C));
         pragma
           Loop_Invariant
             (for all D in 0 .. C - 1 =>
                Head (D)'Initialized
                and then Tail (D)'Initialized
                and then Head (D) = Through (Text, 1, D) + 1
                and then Tail (D) = Through (Text, 1, D + 1));
         Next_Bucket (Text, 2, C + 1);
         Head (C) := Total + 1;
         Total :=
           Total
           + Hist (C) (True, True)
           + Hist (C) (True, False)
           + Hist (C) (False, True)
           + Hist (C) (False, False)
           + Boolean'Pos (C = Symbol'Pos (T (1)));
         Tail (C) := Total;
      end loop;
   end Bucket_Bounds;

   procedure Open_Queues
     (T                       : Symbols;
      First                   : Positive;
      Hist                    : Histogram;
      Write, End_At           : out Cursors;
      Seed_End                : out Bins;
      Left_Total, Right_Total : out Natural)
   is
      Text       : constant Numbers := Keys (T)
      with Ghost;
      Seed_Total : Natural := 0;
   begin
      Left_Total := 0;
      Right_Total := 0;
      for C in Hist'Range loop
         pragma
           Loop_Invariant (Left_Total = Population (Text, First + 1, C, Left));
         pragma
           Loop_Invariant
             (Right_Total = Population (Text, First + 1, C, Right));
         pragma
           Loop_Invariant
             (Seed_Total
                = Population (Text, First + 1, C, Seeds_Only)
                  + Boolean'Pos (Symbol'Pos (T (First)) < C));
         pragma
           Loop_Invariant
             (for all D in 0 .. C - 1 =>
                Write (D, True)'Initialized
                and then Write (D, False)'Initialized
                and then End_At (D, True)'Initialized
                and then End_At (D, False)'Initialized
                and then Seed_End (D)'Initialized
                and then Write (D, True)
                         = Population (Text, First + 1, D, Left) + 1
                and then Write (D, False)
                         = Population (Text, First + 1, D, Right) + 1
                and then Seed_End (D)
                         = Population (Text, First + 1, D + 1, Left)
                and then End_At (D, False)
                         = Population (Text, First + 1, D + 1, Right)
                and then End_At (D, True)
                         = Population (Text, First + 1, D + 1, Seeds_Only)
                           + Boolean'Pos (Symbol'Pos (T (First)) <= D));
         Next_Queue_Bucket (Text, First + 1, C + 1);
         Write (C, True) := Left_Total + 1;
         Left_Total :=
           Left_Total + Hist (C) (True, True) + Hist (C) (False, True);
         Seed_End (C) := Left_Total;
         Write (C, False) := Right_Total + 1;
         Right_Total :=
           Right_Total + Hist (C) (True, False) + Hist (C) (False, False);
         End_At (C, False) := Right_Total;
         Seed_Total :=
           Seed_Total
           + Hist (C) (False, True)
           + Boolean'Pos (C = Symbol'Pos (T (First)));
         End_At (C, True) := Seed_Total;
      end loop;
      Queue_Totals (Text, First + 1, Hist'Last + 1);
   end Open_Queues;
   procedure Place_Seeds
     (T : Symbols; Pos : Slots; Seed_End : in out Bins; SA : out Slots)
   is
      Text   : constant Numbers := Keys (T)
      with Ghost;
      First  : constant Positive := Pos (1);
      M      : constant Positive := Pos'Last;
      function Rows return Positions
      with
        Ghost,
        Pre  =>
          Landmarks (Text, Pos)
          and then Pos'Length > 0
          and then First = Pos (1)
          and then (for all V of Text => V > 0)
          and then (for all I in Pos'Range =>
                      (for all J in I + 1 .. Pos'Last => Pos (I) < Pos (J))),
        Post =>
          Rows'Result'First = 2
          and then Rows'Result'Last = Pos'Last
          and then (for all I in 2 .. Pos'Last =>
                      Rows'Result (I) in Text'Range
                      and then Rows'Result (I)
                               = Seed_Cursor
                                   (Text, First, Pos (I) + 1, Text (Pos (I)))
                      and then (for all J in I + 1 .. Pos'Last =>
                                  Rows'Result (I) /= Rows'Result (J)))
      is
         R : Positions (2 .. Pos'Last) := [others => 1];
      begin
         for I in reverse R'Range loop
            Seed_Row (Text, First, Pos (I));
            R (I) := Seed_Cursor (Text, First, Pos (I) + 1, Text (Pos (I)));
            for J in I + 1 .. Pos'Last loop
               Separate_Seeds (Text, First, Pos (I), Pos (J));
               pragma
                 Loop_Invariant (for all H in I + 1 .. J => R (H) /= R (I));
            end loop;
            pragma
              Loop_Invariant
                (for all H in I .. Pos'Last =>
                   R (H) in Text'Range
                   and then R (H)
                            = Seed_Cursor
                                (Text, First, Pos (H) + 1, Text (Pos (H)))
                   and then (for all J in H + 1 .. Pos'Last =>
                               R (H) /= R (J)));
         end loop;
         return R;
      end Rows;
      At_Row : constant Positions := Rows
      with Ghost;
      procedure Gap (A, B : Positive)
      with
        Ghost,
        Pre  =>
          Text'First = 1
          and then Text'Length < BWT.Max_Length
          and then First in 2 .. Text'Last
          and then A in First + 1 .. B
          and then B <= Text'Last + 1
          and then Seeds (Text, A) = Seeds (Text, B)
          and then Seed_End'Last < BWT.Max_Length,
        Post =>
          (for all C in Seed_End'Range =>
             Seed_Cursor (Text, First, A, C + 1)
             = Seed_Cursor (Text, First, B, C + 1))
      is
      begin
         for C in Seed_End'Range loop
            Seed_Interval (Text, A, B, C + 1);
            pragma
              Loop_Invariant
                (for all D in Seed_End'First .. C =>
                   Seed_Cursor (Text, First, A, D + 1)
                   = Seed_Cursor (Text, First, B, D + 1));
         end loop;
      end Gap;
   begin
      Gap (Pos (M) + 1, Text'Last + 1);
      for I in reverse 1 .. M loop
         pragma
           Loop_Invariant
             (for all C in Seed_End'Range =>
                Seed_End (C) = Seed_Cursor (Text, First, Pos (I) + 1, C + 1));
         pragma
           Loop_Invariant
             (for all C in Seed_End'Range =>
                Filled
                  (SA,
                   Seed_End (C),
                   Population (Text, First + 1, C + 1, Left)));
         pragma
           Loop_Invariant
             (for all J in I + 1 .. M =>
                SA (At_Row (J))'Initialized
                and then SA (At_Row (J)) = Pos (J));
         exit when I = 1;
         declare
            P : constant Positive := Pos (I);
            C : constant Natural := Symbol'Pos (T (P));
         begin
            pragma Assert (Pos (I - 1) + 1 < P);
            Seed_Row (Text, First, P);
            pragma Assert (Seed_End (C) = At_Row (I));
            pragma
              Assert
                (for all D in Seed_End'Range =>
                   Seed_Cursor (Text, First, P, D + 1)
                   = Seed_End (D) - Boolean'Pos (C = D));
            SA (Seed_End (C)) := P;
            pragma
              Assert
                (for all J in I .. M =>
                   SA (At_Row (J))'Initialized
                   and then SA (At_Row (J)) = Pos (J));
            Seed_End (C) := Seed_End (C) - 1;
            pragma
              Assert
                (for all D in Seed_End'Range =>
                   Seed_End (D) = Seed_Cursor (Text, First, P, D + 1));
            Gap (Pos (I - 1) + 1, P);
         end;
      end loop;
   end Place_Seeds;
   procedure Reseed
     (T            : Symbols;
      Pos, Ordered : Slots;
      Hist         : Histogram;
      Tail         : Bins;
      SA           : out Slots)
   is
      package LO renames Landmark_Order;
      Text       : constant Numbers := Keys (T)
      with Ghost;
      Map        : constant Positions := LO.Target_Rows (Text, Pos, Ordered)
      with Ghost;
      Rows       : constant Slots := LO.Expected (Text, Pos, Ordered, Map)
      with Ghost;
      First      : constant Positive := Pos (1);
      Begin_Seed : Positive := 1;
      Fill       : Positive := 1;
      procedure Copy_Slice (From, Lo, Hi, Src : Positive)
      with
        Pre  =>
          SA'First = 1
          and then Rows'First = 1
          and then SA'Last = Rows'Last
          and then Rows'Last < BWT.Max_Length
          and then From <= Lo
          and then Lo in 1 .. Hi
          and then Hi in SA'Range
          and then Src in Ordered'Range
          and then Ordered'Last < BWT.Max_Length
          and then Src + (Hi - Lo) <= Ordered'Last
          and then (for all R in 1 .. From - 1 =>
                      SA (R)'Initialized and then SA (R) = Rows (R))
          and then (for all R in From .. Lo - 1 => Rows (R) = 0)
          and then (for all R in Lo .. Hi =>
                      Rows (R) = Ordered (Src + (R - Lo))),
        Post =>
          (for all R in 1 .. Hi =>
             SA (R)'Initialized and then SA (R) = Rows (R))
      is
      begin
         SA (From .. Lo - 1) := [others => 0];
         SA (Lo .. Hi) := Ordered (Src .. Src + (Hi - Lo));
         pragma
           Assert (for all R in Lo .. Hi => SA (R) = Ordered (Src + (R - Lo)));
      end Copy_Slice;
   begin
      for C in 0 .. Tail'Last + 1 loop
         pragma
           Loop_Invariant
             (Begin_Seed in 1 .. Ordered'Last + 1
                and then Begin_Seed = LO.Cut (Text, First, C) + 1);
         pragma
           Loop_Invariant
             (Fill = (if Begin_Seed = 1 then 1 else Map (Begin_Seed - 1) + 1));
         pragma
           Loop_Invariant
             (for all R in 1 .. Fill - 1 =>
                SA (R)'Initialized and then SA (R) = Rows (R));
         exit when C > Tail'Last;
         Next_Bucket (Text, 2, C + 1);
         LO.Count_Letter (Text, Pos, C + 1);
         declare
            Count      : constant Natural :=
              Hist (C) (False, True)
              + Boolean'Pos (C = Symbol'Pos (T (First)));
            First_Slot : constant Positive := Tail (C) - Count + 1;
         begin
            if Count > 0 then
               LO.Slice
                 (Text,
                  Pos,
                  Ordered,
                  Map,
                  Rows,
                  C + 1,
                  Begin_Seed,
                  Fill,
                  Count);
               Copy_Slice (Fill, First_Slot, Tail (C), Begin_Seed);
               Begin_Seed := Begin_Seed + Count;
               Fill := Tail (C) + 1;
            end if;
         end;
      end loop;
      LO.Within_Cut (Text, Pos, Ordered, Tail'Last + 1);
      pragma Assert (Text (Ordered (Ordered'Last)) <= Tail'Last + 1);
      pragma Assert (LO.Cut (Text, First, Tail'Last + 1) = Ordered'Last);
      pragma
        Assert
          (Begin_Seed = Ordered'Last + 1 and then Fill = Map (Map'Last) + 1);
      pragma Assert (for all J in Map'Range => Map (J) < Fill);
      pragma Assert (for all R in Fill .. T'Last => Rows (R) = 0);
      SA (Fill .. T'Last) := [others => 0];
      pragma
        Assert
          (for all R in SA'Range =>
             SA (R)'Initialized and then SA (R) = Rows (R));
      LO.Same_Seeds (Keys (T), Rows, SA);
   end Reseed;
end BWT_Induced.Suffixes.Fast.Classification;
