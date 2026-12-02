package body BWT_Induced.Suffixes.Fast.Naming
  with SPARK_Mode
is
   procedure Check_Tags
     (Text : Numbers; Pos : Slots; Rows : Positions; List : Slots) is
   begin
      Fast.Names.Landmark_Spacing (Text, Pos);
      pragma
        Assert
          (for all J in Pos'Range =>
             Pos (J) >= Pos (1)
             and then I.Eligible (Text, Pos (1), Pos (J), I.Landmarks));
      pragma Assert (for all R in Rows'Range => abs List (R) = Rows (R));
      for R in Rows'Range loop
         declare
            P : constant Positive := Rows (R);
            J : constant Positive := Pos'Last - F.Seeds (Text, P + 1);
         begin
            pragma Assert (Pos (J) = abs List (R));
         end;
         pragma
           Loop_Invariant
             (for all H in 1 .. R =>
                Pos'Last - F.Seeds (Text, Rows (H) + 1) in Pos'Range
                and then Pos (Pos'Last - F.Seeds (Text, Rows (H) + 1))
                         = abs List (H));
      end loop;
      pragma Assert (for all V of List => (for some P of Pos => P = abs V));
      for J in Pos'Range loop
         pragma
           Assert (D.Row (Text, Pos (1), Pos (J), I.Landmarks) in Rows'Range);
         declare
            R : constant Positive :=
              D.Row (Text, Pos (1), Pos (J), I.Landmarks);
         begin
            pragma
              Assert
                (Pos (J) >= Pos (1)
                   and then Rows (R) = Pos (J)
                   and then abs List (R) = Pos (J));
         end;
         pragma
           Loop_Invariant
             (for all H in 1 .. J => (for some V of List => abs V = Pos (H)));
      end loop;
      pragma
        Assert
          (for all R in List'Range =>
             (for all S in R + 1 .. List'Last => Rows (R) /= Rows (S)));
   end Check_Tags;

   procedure Half_Indices
     (Text : Numbers; Pos : Slots; Rows : Positions; List : Slots) is
   begin
      Check_Tags (Text, Pos, Rows, List);
      Fast.Names.Indexing.Tagged_Halves (Pos, List, Text'Last / 2);
   end Half_Indices;

   procedure Indexed
     (Text        : Numbers;
      Pos         : Slots;
      Rows        : Positions;
      List, Index : Slots;
      Classes     : Natural) is
   begin
      for J in Pos'Range loop
         Link (Text, Pos, Rows, List, J);
         declare
            R : constant Positive :=
              D.Row (Text, Pos (1), Pos (J), I.Landmarks);
         begin
            Labels (Text, Pos, Rows, List, R);
            pragma Assert (abs List (R) = Pos (J));
         end;
         pragma
           Loop_Invariant
             (for all H in 1 .. J =>
                (declare
                   R : constant Natural :=
                     D.Row (Text, Pos (1), Pos (H), I.Landmarks);
                 begin
                   R in Rows'Range
                   and then Pos (H) / 2 in Index'Range
                   and then Index (Pos (H) / 2)'Initialized
                   and then Index (Pos (H) / 2) in 0 .. Classes - 1
                   and then Dense (Text, Rows, R) = Index (Pos (H) / 2) + 1));
      end loop;
   end Indexed;

   procedure After_Mark (List : Slots; R, Last : Positive)
   with
     Pre                =>
       List'First = 1
       and then R in List'Range
       and then Last in R .. List'Last
       and then List'Last < BWT.Max_Length,
     Post               =>
       Marks (List, Last)
       >= Marks (List, R - 1) + Boolean'Pos (List (Last) < 0),
     Subprogram_Variant => (Decreases => Last - R)
   is
   begin
      if R < Last then
         After_Mark (List, R, Last - 1);
      end if;
   end After_Mark;

   procedure Labels
     (Text : Numbers;
      Pos  : Slots;
      Rows : Positions;
      List : Slots;
      R    : Positive) is
   begin
      if R > 1 then
         Labels (Text, Pos, Rows, List, R - 1);
         pragma
           Assert ((List (R - 1) < 0) = FC.Start (Text, Rows, I.Landmarks, R));
      end if;
      After_Mark (List, R, List'Last);
   end Labels;

   procedure End_Agrees
     (Text : Numbers;
      Pos  : Slots;
      Rows : Positions;
      List : Slots;
      J, K : Positive)
   with
     Pre                =>
       Signed_List (Text, Pos, Rows, List)
       and then J in Rows'Range
       and then K in J .. Rows'Last,
     Post               =>
       (Fast.Names.End_Of_Group (List, J) = Fast.Names.End_Of_Group (List, K))
       = (Dense (Text, Rows, J) = Dense (Text, Rows, K)),
     Subprogram_Variant => (Decreases => K - J)
   is
   begin
      if J < K then
         End_Agrees (Text, Pos, Rows, List, J + 1, K);
         FC.Between (Text, Pos (1), Rows, I.Landmarks, True, J + 1, K);
         pragma
           Assert
             (Dense (Text, Rows, J + 1)
                = Dense (Text, Rows, J) + Boolean'Pos (List (J) < 0));
      end if;
   end End_Agrees;

   procedure Link
     (Text : Numbers;
      Pos  : Slots;
      Rows : Positions;
      List : Slots;
      J    : Positive) is
   begin
      Fast.Names.Landmark_Spacing (Text, Pos);
      pragma Assert (I.Eligible (Text, Pos (1), Pos (J), I.Landmarks));
      declare
         R : constant Positive := D.Row (Text, Pos (1), Pos (J), I.Landmarks);
      begin
         pragma Assert (Rows (R) = Pos (J) and then abs List (R) = Pos (J));
         pragma Assert (for some V of List => abs V = Pos (J));
         declare
            H : constant Positive := Fast.Names.Signed_Row (List, Pos (J));
         begin
            pragma
              Assert
                (abs List (H) = Pos (J)
                   and then List (H)
                            = FC.Signed (Text, Rows, I.Landmarks, False, H));
            pragma Assert (Rows (H) = Pos (J));
         end;
      end;
   end Link;

   function Relation_Of (X, Y : Natural) return O.Relation
   is (if X < Y then O.Less elsif X > Y then O.Greater else O.Equal);

   procedure Pair
     (Text   : Numbers;
      Pos    : Slots;
      Rows   : Positions;
      List   : Slots;
      P, Q   : Positive;
      By_End : Boolean)
   with
     Pre  =>
       Signed_List (Text, Pos, Rows, List)
       and then P in Rows'Range
       and then Q in Rows'Range,
     Post =>
       O.Fragment (Text, Rows (P), Rows (Q), False)
       = Relation_Of
           (Name_At (Text, Rows, List, P, By_End),
            Name_At (Text, Rows, List, Q, By_End))
   is
      Lo : constant Positive := Positive'Min (P, Q);
      Hi : constant Positive := Positive'Max (P, Q);
   begin
      FC.Between (Text, Pos (1), Rows, I.Landmarks, True, Lo, Hi);
      FC.Ordered_Pair (Text, Pos (1), Rows, I.Landmarks, Lo, Hi);
      End_Agrees (Text, Pos, Rows, List, Lo, Hi);
      Fast.Names.Group_Relation (List, Lo, Hi);
      O.Fragment_Reverse (Text, Rows (Lo), Rows (Hi), False);
   end Pair;

   procedure Blocks
     (Text, Reduced : Numbers;
      Pos           : Slots;
      Rows          : Positions;
      List          : Slots;
      By_End        : Boolean)
   is
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", O.Fragment);
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Name_At);
      Map : constant Positions :=
        [for J in Pos'Range => D.Row (Text, Pos (1), Pos (J), I.Landmarks)];
      procedure Row_Of_Blocks (J : Positive)
      with
        Pre  =>
          Signed_List (Text, Pos, Rows, List)
          and then Reduced'First = 1
          and then Reduced'Last = Pos'Last
          and then J in Pos'Range
          and then Map'First = 1
          and then Map'Last = Pos'Last
          and then (for all H in Pos'Range =>
                      Map (H) in Rows'Range
                      and then Rows (Map (H)) = Pos (H)
                      and then Reduced (H)
                               = Name_At (Text, Rows, List, Map (H), By_End)),
        Post =>
          (for all H in Pos'Range =>
             O.Fragment (Text, Pos (J), Pos (H), False)
             = Relation_Of (Reduced (J), Reduced (H)))
      is
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", O.Fragment);
         pragma
           Annotate
             (GNATprove, Hide_Info, "Expression_Function_Body", Name_At);
      begin
         for K in Pos'Range loop
            Pair (Text, Pos, Rows, List, Map (J), Map (K), By_End);
            pragma
              Loop_Invariant
                (for all H in 1 .. K =>
                   O.Fragment (Text, Pos (J), Pos (H), False)
                   = Relation_Of (Reduced (J), Reduced (H)));
         end loop;
      end Row_Of_Blocks;
   begin
      Fast.Names.Landmark_Spacing (Text, Pos);
      pragma
        Assert
          (for all J in Pos'Range =>
             I.Eligible (Text, Pos (1), Pos (J), I.Landmarks));
      pragma
        Assert
          (for all J in Pos'Range =>
             Map (J) in Rows'Range
             and then Rows (Map (J)) = Pos (J)
             and then Reduced (J)
                      = Name_At (Text, Rows, List, Map (J), By_End));
      pragma Assert (O.Word (Reduced));
      for J in Pos'Range loop
         Row_Of_Blocks (J);
         pragma
           Loop_Invariant
             (for all J1 in 1 .. J =>
                (for all H in Pos'Range =>
                   O.Fragment (Text, Pos (J1), Pos (H), False)
                   = Relation_Of (Reduced (J1), Reduced (H))));
      end loop;
   end Blocks;

   procedure Initial_Blocks
     (Text : Numbers; Pos : Slots; Rows : Positions; List : Slots)
   is
      N : constant Numbers :=
        Fast.Names.Initial_Text (Pos, List, Text'Last / 2);
   begin
      for J in Pos'Range loop
         Link (Text, Pos, Rows, List, J);
         pragma
           Loop_Invariant
             (for all H in 1 .. J =>
                (declare
                   R : constant Natural :=
                     D.Row (Text, Pos (1), Pos (H), I.Landmarks);
                 begin
                   R in Rows'Range
                   and then N (H) = Name_At (Text, Rows, List, R, True)));
      end loop;
      Blocks (Text, N, Pos, Rows, List, True);
   end Initial_Blocks;

   procedure Unique
     (Text : Numbers; Pos : Slots; Rows : Positions; List, Ordered : Slots)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", O.Compare);
      pragma
        Annotate
          (GNATprove, Hide_Info, "Expression_Function_Body", O.Fragment);
   begin
      Check_Tags (Text, Pos, Rows, List);
      for J in reverse List'Range loop
         pragma Loop_Invariant (Marks (List, J) = J);
         pragma
           Loop_Invariant (for all K in J + 1 .. List'Last => List (K) < 0);
      end loop;
      pragma Assert (for all J in List'Range => List (J) < 0);
      pragma
        Assert
          (for all R in Rows'Range =>
             Ordered (R) = Rows (R)
             and then Fast.Names.End_Of_Group (List, R) = R);
      for J in 1 .. Rows'Last - 1 loop
         Pair (Text, Pos, Rows, List, J, J + 1, True);
         O.Block_Order (Text, Rows (J), Rows (J + 1), False);
         pragma
           Assert (O.Compare (Text, Ordered (J), Ordered (J + 1)) = O.Less);
         pragma
           Loop_Invariant
             (for all X in 1 .. J =>
                O.Compare (Text, Ordered (X), Ordered (X + 1)) = O.Less);
      end loop;
      LO.Sorted_Pairs (Text, Ordered);
      for P in 2 .. Text'Last loop
         if F.Seed (Text, P) then
            declare
               J : constant Positive := Pos'Last - F.Seeds (Text, P + 1);
            begin
               pragma Assert (Pos (J) = P);
               Link (Text, Pos, Rows, List, J);
               pragma
                 Assert (Ordered (D.Row (Text, Pos (1), P, I.Landmarks)) = P);
            end;
         end if;
         pragma
           Loop_Invariant
             (for all Q in 2 .. P =>
                (if F.Seed (Text, Q) then (for some V of Ordered => V = Q)));
      end loop;
   end Unique;
end BWT_Induced.Suffixes.Fast.Naming;
