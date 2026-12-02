with BWT.Permutations;

package body BWT_Induced.Suffixes.Fast.Layout
  with SPARK_Mode
is
   procedure Bucket (Text : Numbers; P : Positive) is
      C : constant Positive := Text (P);
      function Count (I : Natural) return Natural
      is (Induction.Rank (Text, 1, P, Induction.Complete, I))
      with
        Pre =>
          O.Word (Text)
          and then P in Text'Range
          and then Text'Length >= 2
          and then I <= Text'Last;
      function Remaining (I : Natural) return Natural
      is (F.Occ (Text, Positive'Max (2, I + 1), C, False, True))
      with
        Pre =>
          O.Word (Text)
          and then P in Text'Range
          and then Text'Length >= 2
          and then I <= Text'Last;
   begin
      for I in Text'Range loop
         if F.L_Type (Text, P)
           and then I > 1
           and then F.Seed (Text, I)
           and then Text (I) = C
         then
            O.Phase_Order (Text, P, I);
            O.Reverse_Order (Text, P, I);
         end if;
         if P = Text'Last and then I /= P and then Text (I) = C then
            pragma Assert (O.Compare (Text, I + 1, P + 1) = O.Greater);
         end if;
         pragma
           Loop_Invariant
             (Count (I) + F.Through (Text, I + 1, C - 1)
                >= F.Through (Text, 1, C - 1) + Boolean'Pos (I >= P));
         pragma
           Loop_Invariant
             (Count (I) + F.Through (Text, I + 1, C)
                <= F.Through (Text, 1, C));
         pragma
           Loop_Invariant
             (if P = Text'Last
                then
                  Count (I) + F.Through (Text, I + 1, C - 1)
                  = F.Through (Text, 1, C - 1) + Boolean'Pos (I >= P));
         pragma
           Loop_Invariant
             (if F.L_Type (Text, P)
                then
                  Count (I) + F.Through (Text, I + 1, C) - Remaining (I)
                  <= F.Through (Text, 1, C) - Remaining (0));
      end loop;
   end Bucket;

   function All_Rows (Text : Numbers) return Positions is
      Map : Positions (Text'Range) := [others => 1];
   begin
      for P in Text'Range loop
         Bucket (Text, P);
         Map (P) := Row (Text, P);
         for Q in 1 .. P - 1 loop
            Induction.Rank_Order (Text, 1, P, Q, Induction.Complete);
            pragma Loop_Invariant (for all J in 1 .. Q => Map (J) /= Map (P));
         end loop;
         pragma
           Loop_Invariant
             (for all I in 1 .. P =>
                Map (I) in Text'Range and then Map (I) = Row (Text, I));
         pragma
           Loop_Invariant
             (for all I in 1 .. P =>
                (for all J in 1 .. I - 1 => Map (I) /= Map (J)));
      end loop;
      pragma Assert (BWT.Ranks.Permutation (Map));
      return BWT.Permutations.Inverse (Map);
   end All_Rows;
   function Locations (Text : Numbers; Seeds : Slots) return Slots is
      Loc : Slots (Text'Range) := [others => 0];
   begin
      for R in Seeds'Range loop
         if Seeds (R) > 0 then
            pragma Assert (for all J in 1 .. R - 1 => Seeds (J) /= Seeds (R));
            Loc (Seeds (R)) := R;
         end if;
         pragma
           Loop_Invariant
             (for all I in 1 .. R =>
                (if Seeds (I) > 0 then Loc (Seeds (I)) = I));
         pragma
           Loop_Invariant
             (for all P in Loc'Range =>
                Loc (P) = 0
                or else (Loc (P) in 1 .. R and then Seeds (Loc (P)) = P));
      end loop;
      for P in Text'Range loop
         if P > 1 and then F.Seed (Text, P) then
            pragma Assert (for some I in Seeds'Range => Seeds (I) = P);
            pragma Assert (Loc (P) in Seeds'Range);
         end if;
         pragma
           Loop_Invariant
             (for all I in 1 .. P =>
                (if I > 1 and then F.Seed (Text, I)
                 then Loc (I) in Seeds'Range and then Seeds (Loc (I)) = I
                 else Loc (I) = 0));
      end loop;
      return Loc;
   end Locations;

   procedure Through_Order (Text : Numbers; P : Positive; Low, High : Natural)
   is
   begin
      if P <= Text'Last then
         Through_Order (Text, P + 1, Low, High);
      end if;
   end Through_Order;

   procedure Visit_Order (Text : Numbers; Seeds, Loc : Slots; P, Q : Positive)
   is
      procedure Bounds (P : Positive)
      with
        Pre  =>
          Placed (Text, Seeds, Loc)
          and then P in Text'Range
          and then Visited (Text, P),
        Post =>
          Visit (Text, Loc, P)
          in F.Through (Text, 1, Text (P) - 1)
           + 1
           .. F.Through (Text, 1, Text (P))
          and then ((Visit (Text, Loc, P)
                     <= F.Through (Text, 1, Text (P))
                        - F.Occ (Text, 2, Text (P), False, True))
                    = F.L_Type (Text, P))
      is
      begin
         Bucket (Text, P);
         if not F.L_Type (Text, P) then
            F.Next_Bucket (Text, 2, Text (P));
            pragma Assert (Seeds (Loc (P)) = P);
         end if;
      end Bounds;
   begin
      Bounds (P);
      Bounds (Q);
      if Text (P) < Text (Q) then
         Through_Order (Text, 1, Text (P), Text (Q) - 1);
      elsif Text (Q) < Text (P) then
         Through_Order (Text, 1, Text (Q), Text (P) - 1);
      elsif F.L_Type (Text, P) and then F.L_Type (Text, Q) then
         Induction.Rank_Order (Text, 1, P, Q, Induction.Complete);
      elsif F.L_Type (Text, P) then
         O.Phase_Order (Text, P, Q);
      elsif F.L_Type (Text, Q) then
         O.Phase_Order (Text, Q, P);
         O.Reverse_Order (Text, Q, P);
      else
         pragma Assert (Seeds (Loc (P)) = P and then Seeds (Loc (Q)) = Q);
         O.Reverse_Order (Text, Q, P);
      end if;
   end Visit_Order;
   procedure Direction (Text : Numbers; Seeds, Loc : Slots; P : Positive) is
   begin
      Bucket (Text, P);
      if P < Text'Last then
         Bucket (Text, P + 1);
         O.Class_Order (Text, P);
         if F.L_Type (Text, P) then
            pragma Assert (Visited (Text, P + 1));
            Visit_Order (Text, Seeds, Loc, P, P + 1);
            O.Reverse_Order (Text, P, P + 1);
            Visit_Order (Text, Seeds, Loc, P + 1, P);
         else
            Induction.Rank_Order (Text, 1, P, P + 1, Induction.Complete);
         end if;
      end if;
   end Direction;

   procedure Sources_In_Order
     (Text : Numbers; Seeds, Loc : Slots; P, Q : Positive) is
   begin
      Direction (Text, Seeds, Loc, P);
      Direction (Text, Seeds, Loc, Q);
      Induction.Rank_Order (Text, 1, P, Q, Induction.Complete);
      pragma Assert (O.Compare (Text, P, Q) = O.Less);
      if P /= Text'Last then
         pragma Assert (O.Compare (Text, P + 1, Q + 1) = O.Less);
         pragma Assert (Q /= Text'Last);
         if F.L_Type (Text, P) then
            Visit_Order (Text, Seeds, Loc, P + 1, Q + 1);
         else
            Induction.Rank_Order (Text, 1, P + 1, Q + 1, Induction.Complete);
         end if;
      end if;
   end Sources_In_Order;
   procedure Forward_Read
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions; I : Positive)
   is
      V : constant Natural := Forward_Value (Text, Seeds (I), Full (I));
   begin
      if V in 2 .. Tags.Flag - 1 then
         if F.L_Type (Text, Full (I)) then
            pragma
              Assert
                (V = Full (I)
                   and then Row (Text, V) = I
                   and then F.L_Type (Text, V - 1));
         else
            pragma
              Assert
                (V = Seeds (I) and then Loc (V) = I and then F.Seed (Text, V));
         end if;
         pragma Assert (V in 2 .. Text'Last and then F.L_Type (Text, V - 1));
         pragma Assert (Visit (Text, Loc, V) = I);
      end if;
   end Forward_Read;

   procedure Forward_Write
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions; P : Positive)
   is
      Q : constant Positive := P + 1;
   begin
      Direction (Text, Seeds, Loc, P);
      if not F.L_Type (Text, Q) then
         declare
            R : constant Positive := Loc (Q);
            A : constant Positive := Full (R);
         begin
            pragma Assert (Seeds (R) = Q);
            if F.L_Type (Text, A) then
               Visit_Order (Text, Seeds, Loc, A, Q);
               pragma
                 Assert
                   (Visit (Text, Loc, A) = R
                      and then Visit (Text, Loc, Q) = R);
            end if;
            pragma Assert (not F.L_Type (Text, A));
         end;
      end if;
   end Forward_Write;

   procedure Backward_Read
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions; I : Positive) is
   begin
      pragma Assert (Row (Text, Full (I)) = I);
      if Emitted (Backward_Value (Text, Full (I))) > 0 then
         pragma
           Assert (Full (I) > 1 and then not F.L_Type (Text, Full (I) - 1));
         pragma Assert (Source (Text, Loc, Full (I) - 1) = I);
      end if;
   end Backward_Read;

   procedure Backward_Write
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions; P : Positive) is
   begin
      Direction (Text, Seeds, Loc, P);
   end Backward_Write;
end BWT_Induced.Suffixes.Fast.Layout;
