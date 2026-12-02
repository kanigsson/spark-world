with BWT.Permutations;

package body BWT_Induced.Suffixes.Fast.Partial
  with SPARK_Mode
is
   use type O.Relation;
   procedure Next (Text : Numbers; First, P : Positive; C : Natural; S : Phase)
   is
   begin
      null;
   end Next;

   procedure Bucket (Text : Numbers; First, P : Positive; S : Phase) is
      C : constant Positive := Text (P);
      function Count (N : Natural) return Natural
      is (I.Rank (Text, First, P, S, N))
      with
        Pre =>
          Valid (Text, First) and then P in Text'Range and then N <= Text'Last;
   begin
      for H in Text'Range loop
         Next (Text, First, H, C - 1, S);
         Next (Text, First, H, C, S);
         if H = P then
            I.Total_Order (Text, H, P, S);
         elsif P = Text'Last and then Text (H) = C then
            pragma Assert (F.L_Type (Text, P));
            if F.L_Type (Text, H) then
               pragma
                 Assert (O.Fragment (Text, H + 1, P + 1, True) = O.Greater);
            end if;
            pragma Assert (not I.LE (Text, H, P, S));
         end if;
         pragma
           Loop_Invariant
             (Count (H) + Remaining (Text, First, H + 1, C - 1, S)
                >= Remaining (Text, First, 1, C - 1, S)
                   + Boolean'Pos (H >= P));
         pragma
           Loop_Invariant
             (Count (H) + Remaining (Text, First, H + 1, C, S)
                <= Remaining (Text, First, 1, C, S));
         pragma
           Loop_Invariant
             (if P = Text'Last
                then
                  Count (H) + Remaining (Text, First, H + 1, C - 1, S)
                  = Remaining (Text, First, 1, C - 1, S)
                    + Boolean'Pos (H >= P));
      end loop;
   end Bucket;

   procedure Type_Bound (Text : Numbers; First, P : Positive; S : Phase) is
      C : constant Positive := Text (P);
      function Remaining_L (From : Positive) return Integer
      is (Remaining (Text, First, From, C, S)
          - F.Occ
              (Text, Positive'Max (From, First + 1), C, False, S = I.Forward))
      with Pre => Valid (Text, First) and then From <= Text'Last + 1;
   begin
      for H in Text'Range loop
         Next (Text, First, H, C, S);
         if H = P then
            I.Total_Order (Text, P, P, S);
         end if;
         pragma
           Loop_Invariant
             (if F.L_Type (Text, P)
                then
                  I.Rank (Text, First, P, S, H) + Remaining_L (H + 1)
                  <= End_L (Text, First, C, S)
                else
                  I.Rank (Text, First, P, S, H) + Remaining_L (H + 1)
                  >= End_L (Text, First, C, S) + Boolean'Pos (H >= P));
      end loop;
   end Type_Bound;

   procedure Seed_Position (Text : Numbers; First, P : Positive) is
      C : constant Positive := Text (P);
   begin
      for H in Text'Range loop
         Next (Text, First, H, C, I.Forward);
         if I.Eligible (Text, First, H, I.Forward) and then Text (H) = C then
            pragma
              Assert
                (I.LE (Text, H, P, I.Forward)
                   = (F.L_Type (Text, H) or else H <= P));
         end if;
         pragma
           Loop_Invariant
             (I.Rank (Text, First, P, I.Forward, H)
                + Remaining (Text, First, H + 1, C, I.Forward)
                - F.Occ (Text, Positive'Max (H, P) + 1, C, False, True)
                = F.Seed_Cursor (Text, First, P + 1, C));
      end loop;
   end Seed_Position;
   procedure Rank_Permutation
     (Text : Numbers; First : Positive; S : Phase; List, Map : Positions)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", I.Rank);
   begin
      for R in Map'Range loop
         for J in R + 1 .. Map'Last loop
            I.Rank_Order (Text, First, List (R), List (J), S);
            pragma
              Loop_Invariant (for all H in R + 1 .. J => Map (R) /= Map (H));
         end loop;
         pragma
           Loop_Invariant
             (for all Q in 1 .. R =>
                (for all H in Q + 1 .. Map'Last => Map (Q) /= Map (H)));
      end loop;
   end Rank_Permutation;

   function All_Rows
     (Text : Numbers; First : Positive; S : Phase) return Positions
   is
      N         : constant Natural := Total (Text, First, S);
      List, Map : Positions (1 .. N) := [others => 1];
      Number    : Slots (Text'Range) := [others => 0];
      Used      : Natural := 0;
   begin
      for P in Text'Range loop
         Next (Text, First, P, Natural'Last, S);
         if I.Eligible (Text, First, P, S) then
            Used := Used + 1;
            List (Used) := P;
            Number (P) := Used;
         end if;
         pragma
           Loop_Invariant
             (Used + Remaining (Text, First, P + 1, Natural'Last, S) = N);
         pragma
           Loop_Invariant
             (for all R in 1 .. Used =>
                List (R) in 1 .. P
                and then I.Eligible (Text, First, List (R), S)
                and then Number (List (R)) = R);
         pragma
           Loop_Invariant
             (for all Q in 1 .. P =>
                (if I.Eligible (Text, First, Q, S)
                 then Number (Q) in 1 .. Used and then List (Number (Q)) = Q));
      end loop;
      pragma Assert (Used = N);
      for R in List'Range loop
         declare
            P    : constant Positive := List (R);
            Kind : constant F.Queue_Kind :=
              (case S is
                 when I.Forward   => F.Left,
                 when I.Backward  => F.Right,
                 when I.Landmarks => F.Seeds_Only);
         begin
            Bucket (Text, First, P, S);
            F.Population_Order (Text, First + 1, Text (P), Natural'Last, Kind);
            pragma Assert (Remaining (Text, First, 1, Text (P), S) <= N);
            Map (R) := Row (Text, First, P, S);
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                Map (J) in 1 .. N
                and then Map (J) = Row (Text, First, List (J), S));
      end loop;
      pragma
        Assert
          (for all R in List'Range =>
             (for all J in R + 1 .. List'Last => List (R) /= List (J)));
      Rank_Permutation (Text, First, S, List, Map);
      declare
         Inv : constant Positions := BWT.Permutations.Inverse (Map);
         A   : constant Positions := [for R in 1 .. N => List (Inv (R))];
      begin
         for P in Text'Range loop
            if I.Eligible (Text, First, P, S) then
               pragma Assert (Map (Number (P)) = Row (Text, First, P, S));
               pragma Assert (Inv (Map (Number (P))) = Number (P));
            end if;
            pragma
              Loop_Invariant
                (for all Q in 1 .. P =>
                   (if I.Eligible (Text, First, Q, S)
                    then
                      Row (Text, First, Q, S) in A'Range
                      and then A (Row (Text, First, Q, S)) = Q));
         end loop;
         return A;
      end;
   end All_Rows;
   procedure Adjacent (Text : Numbers; P : Positive; Incoming : Boolean)
   with
     Pre                =>
       O.Word (Text)
       and then P in Text'Range
       and then (not Incoming or else F.L_Type (Text, P)),
     Post               =>
       O.Fragment (Text, P, P + 1, Incoming)
       = (if F.L_Type (Text, P) then O.Greater else O.Less),
     Subprogram_Variant => (Decreases => Text'Last - P)
   is
   begin
      if P < Text'Last and then Text (P) = Text (P + 1) then
         Adjacent (Text, P + 1, F.L_Type (Text, P));
      end if;
   end Adjacent;

   procedure Direction (Text : Numbers; First, P : Positive; S : Phase) is
   begin
      Bucket (Text, First, P, S);
      if P < Text'Last
        and then ((S = I.Forward and then F.L_Type (Text, P))
                  or else (S = I.Backward and then not F.L_Type (Text, P)))
      then
         Adjacent (Text, P, S = I.Forward);
         I.Rank_Order (Text, First, P, P + 1, S);
      end if;
   end Direction;

   procedure Record_Order (Text : Numbers; First, P, Q : Positive; S : Phase)
   is
      Feed : constant Phase :=
        (if F.L_Type (Text, P) then I.Forward else I.Backward);
   begin
      I.Rank_Order (Text, First, P, Q, S);
      pragma Assert (P /= Q and then I.LE (Text, P, Q, S));
      if Text (P) = Text (Q) and then F.L_Type (Text, P) = F.L_Type (Text, Q)
      then
         if S = I.Forward and then not F.L_Type (Text, P) then
            pragma Assert (I.Key_Order (Text, P, Q, S) = O.Equal);
         elsif Q = Text'Last then
            pragma
              Assert
                (P < Q
                   and then O.Fragment (Text, P + 1, Q + 1, True) = O.Greater);
         elsif P = Text'Last then
            Direction (Text, First, Q, S);
            Bucket (Text, First, Q + 1, Feed);
         else
            Direction (Text, First, P, S);
            Direction (Text, First, Q, S);
            I.Prepend (Text, P, Q, S);
            pragma Assert (I.LE (Text, P + 1, Q + 1, Feed));
            I.Rank_Order (Text, First, P + 1, Q + 1, Feed);
         end if;
      end if;
   end Record_Order;
end BWT_Induced.Suffixes.Fast.Partial;
