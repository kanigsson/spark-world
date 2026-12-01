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
end BWT_Induced.Suffixes.Fast.Classification;
