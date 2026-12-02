package body BWT_Induced.Packing
  with SPARK_Mode
is
   procedure Cleared (A, B : Numbers; P : Positive; K : Natural)
   with
     Ghost,
     Pre                =>
       A'First = 1
       and then B'First = 1
       and then A'Length = B'Length
       and then K <= A'Length
       and then P in A'Range
       and then A (P) /= 0
       and then B (P) = 0
       and then (for all I in A'Range => (if I /= P then A (I) = B (I))),
     Post               => Count (A, K) = Count (B, K) + Boolean'Pos (P <= K),
     Subprogram_Variant => (Decreases => K);
   procedure Cleared (A, B : Numbers; P : Positive; K : Natural) is
   begin
      if K > 0 then
         Cleared (A, B, P, K - 1);
         pragma Assert (if K /= P then A (K) = B (K));
      end if;
   end Cleared;

   procedure Count_Seeds (Names, SA : Numbers; M : Natural) is
      Left : Numbers := Names;
      N    : constant Natural := Names'Length;
   begin
      for I in 1 .. M loop
         pragma Loop_Invariant (Count (Names, N) = Count (Left, N) + (I - 1));
         pragma
           Loop_Invariant
             (for all P in Names'Range =>
                Left (P)
                = (if (for some J in 1 .. I - 1 => SA (J) = P)
                   then 0
                   else Names (P)));
         declare
            Before : constant Numbers := Left;
         begin
            Left (SA (I)) := 0;
            Cleared (Before, Left, SA (I), N);
         end;
      end loop;
      pragma Assert (for all P in Names'Range => Left (P) = 0);
      for K in 0 .. N loop
         pragma Loop_Invariant (Count (Left, K) = 0);
      end loop;
   end Count_Seeds;

   procedure Bound (Names : Numbers; P, K : Natural)
   with
     Ghost,
     Pre                =>
       Names'First = 1 and then P <= K and then K <= Names'Length,
     Post               => Count (Names, P) <= Count (Names, K),
     Subprogram_Variant => (Decreases => K);
   procedure Bound (Names : Numbers; P, K : Natural) is
   begin
      if K > P then
         Bound (Names, P, K - 1);
      end if;
   end Bound;

   procedure Close (E : in out Numbers; Start, Used : Positive)
   with
     Pre  =>
       E'First = 1
       and then E'Length <= BWT.Max_Length
       and then Used < E'Length
       and then Partial_Shape (E, Start, Used),
     Post =>
       Partial_Shape (E, Used + 1, Used + 1)
       and then (for all K in E'Range =>
                   E (K) = (if K = Start then Used else E'Old (K)));
   procedure Close (E : in out Numbers; Start, Used : Positive) is
   begin
      E (Start) := Used;
   end Close;

   procedure Pack
     (Names, Ends : Numbers; M, Labels : Positive; D, E, Pos : out Numbers)
   is
      N     : constant Natural := Names'Length;
      Used  : Natural := 0;
      Start : Positive := 1;
   begin
      E := (others => 0);
      for P in 1 .. N loop
         pragma
           Loop_Invariant (Used = Count (Names, P - 1) and then Used <= M);
         pragma
           Loop_Invariant
             (for all J in 1 .. Used =>
                Pos (J)'Initialized and D (J)'Initialized);
         pragma Loop_Invariant (Partial_Shape (E, Start, Used));
         pragma
           Loop_Invariant
             (for all J in 1 .. Used =>
                Pos (J) in 1 .. P - 1
                and then Names (Pos (J)) in 1 .. Labels
                and then D (J) = Names (Pos (J)) - 1);
         pragma
           Loop_Invariant
             (for all J in 1 .. Used =>
                (J = Start or else E (J) > 0) = (Ends (Pos (J)) > 0));
         pragma
           Loop_Invariant (for all J in 2 .. Used => Pos (J - 1) < Pos (J));
         pragma
           Loop_Invariant
             (for all Q in 1 .. P - 1 =>
                (if Names (Q) > 0
                 then
                   Count (Names, Q) in 1 .. Used
                   and then Pos (Count (Names, Q)) = Q));
         if Names (P) /= 0 then
            Bound (Names, P, N);
            if Used = 0 then
               pragma Assert (for all Q in 1 .. P - 1 => Names (Q) = 0);
               pragma Assert (Ends (P) > 0);
            end if;
            if Ends (P) > 0 then
               if Used > 0 then
                  Close (E, Start, Used);
               end if;
               Start := Used + 1;
            end if;
            Used := Used + 1;
            Pos (Used) := P;
            D (Used) := Names (P) - 1;
         end if;
      end loop;
      pragma Assert (Used = M);
      E (Start) := M;
   end Pack;
   procedure Increasing (Pos : Numbers; A, B : Positive)
   with
     Ghost,
     Pre                =>
       Pos'First = 1
       and then A in Pos'Range
       and then B in A .. Pos'Last
       and then (for all I in 2 .. Pos'Last => Pos (I - 1) < Pos (I)),
     Post               =>
       Pos (A) <= Pos (B) and then (if A < B then Pos (A) < Pos (B)),
     Subprogram_Variant => (Decreases => B);
   procedure Increasing (Pos : Numbers; A, B : Positive) is
   begin
      if A < B then
         Increasing (Pos, A, B - 1);
      end if;
   end Increasing;

   procedure Original_Heads (Names, Ends : Numbers; Rows : BWT.Table) is
   begin
      for P in Names'Range loop
         declare
            F : constant Positive := Rows (P).First;
         begin
            pragma Assert (Rows (F).First = F and then Rows (F).Offset = 0);
            pragma Assert (Ends (F) >= P);
            if Names (P) > 0 then
               pragma Assert (Names (F) > 0);
               pragma
                 Assert
                   (if F < P then (for some Q in 1 .. P - 1 => Names (Q) > 0));
            end if;
         end;
         pragma
           Loop_Invariant
             (for all R in 1 .. P =>
                (if Names (R) > 0
                 then
                   Names (Rows (R).First) > 0
                   and then (if (for all Q in 1 .. R - 1 => Names (Q) = 0)
                             then Ends (R) > 0)));
      end loop;
   end Original_Heads;

   procedure Mapped_Rows (Names, Ends, E, Pos : Numbers; Rows : BWT.Table) is
   begin
      for I in Pos'Range loop
         if E (I) > 0 then
            pragma
              Assert
                (Rows (Pos (I)).Offset = 0
                   and then Rows (Pos (I)).First = Pos (I));
            for J in I + 1 .. E (I) loop
               declare
                  P : constant Positive := Pos (J);
                  F : constant Positive := Rows (P).First;
                  K : constant Positive := Count (Names, F);
               begin
                  pragma Assert (E (J) = 0 and then F < P);
                  pragma Assert (Pos (K) = F);
                  if K >= J then
                     Increasing (Pos, J, K);
                     pragma Assert (False);
                  end if;
                  Increasing (Pos, K, J - 1);
                  pragma Assert (Pos (J - 1) in F .. F + Rows (P).Length - 1);
                  pragma Assert (Rows (Pos (J - 1)).First = F);
               end;
               pragma
                 Loop_Invariant
                   (for all Q in I .. J => Rows (Pos (Q)).First = Pos (I));
            end loop;
         end if;
         pragma
           Loop_Invariant
             (for all K in 1 .. I =>
                (if E (K) > 0
                 then
                   Rows (Pos (K)).Offset = 0
                   and then (for all J in K .. E (K) =>
                               Rows (Pos (J)).First = Pos (K))));
      end loop;
   end Mapped_Rows;
   procedure Block_Extents
     (Lengths, Names, Ends, Pos : Numbers; Rows : BWT.Table) is
   begin
      for I in Pos'Range loop
         declare
            P    : constant Positive := Pos (I);
            F    : constant Positive := Rows (P).First;
            Last : constant Positive := F + Rows (P).Length - 1;
            X    : constant Positive := P + Lengths (P);
         begin
            pragma
              Assert (Ends (F) = Last and then P < X and then X <= Last + 1);
            if I < Pos'Last and then Rows (Pos (I + 1)).First = F then
               pragma Assert (Pos (I + 1) in P + 1 .. Last);
               if Pos (I + 1) < X then
                  pragma Assert (Lengths (Pos (I + 1)) = 0);
                  pragma Assert (False);
               end if;
            end if;
            if X <= Last then
               pragma Assert (Names (X) > 0);
               declare
                  K : constant Positive := Count (Names, X);
               begin
                  pragma Assert (Pos (K) = X);
                  if K <= I then
                     Increasing (Pos, K, I);
                     pragma Assert (False);
                  end if;
                  Increasing (Pos, I + 1, K);
                  pragma Assert (Pos (I + 1) in F .. Last);
                  pragma Assert (Rows (Pos (I + 1)).First = F);
                  pragma Assert (Pos (I + 1) = X);
               end;
            end if;
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                Lengths (Pos (J))
                = (if J < Pos'Last
                     and then Rows (Pos (J + 1)).First = Rows (Pos (J)).First
                   then Pos (J + 1) - Pos (J)
                   else Rows (Pos (J)).Length - Rows (Pos (J)).Offset));
      end loop;
   end Block_Extents;
end BWT_Induced.Packing;
