with BWT_Induced.Suffixes.Fast.Induction;

package body BWT_Induced.Suffixes.Fast.Events
  with SPARK_Mode
is
   use type O.Relation;
   function Build
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions) return S.Insertions
   is
      A : S.Insertions (Full'Range) := [others => (1, True, 0)];
      procedure Pair (P, Q : Positive)
      with
        Pre  =>
          L.Placed (Text, Seeds, Loc)
          and then P in Text'Range
          and then Q in Text'Range
          and then L.Row (Text, P) < L.Row (Text, Q),
        Post =>
          Text (P) <= Text (Q)
          and then (if Text (P) = Text (Q)
                    then
                      (if F.L_Type (Text, P) = F.L_Type (Text, Q)
                       then L.Source (Text, Loc, P) < L.Source (Text, Loc, Q)
                       else F.L_Type (Text, P)))
      is
      begin
         Fast.Induction.Rank_Order (Text, 1, P, Q, Fast.Induction.Complete);
         pragma Assert (O.Compare (Text, P, Q) = O.Less);
         if Text (P) = Text (Q) then
            if F.L_Type (Text, P) = F.L_Type (Text, Q) then
               L.Sources_In_Order (Text, Seeds, Loc, P, Q);
            elsif F.L_Type (Text, Q) then
               O.Phase_Order (Text, Q, P);
               O.Reverse_Order (Text, Q, P);
            end if;
         end if;
      end Pair;
      procedure To_Record (X, Y : S.Insertion)
      with
        Pre  =>
          X.Letter <= Y.Letter
          and then (if X.Letter = Y.Letter
                    then
                      (if X.Forward = Y.Forward
                       then X.Source < Y.Source
                       else X.Forward)),
        Post => S.In_Order (X, Y)
      is
         pragma
           Annotate
             (GNATprove, Unhide_Info, "Expression_Function_Body", S.In_Order);
      begin
         null;
      end To_Record;
   begin
      for I in Full'Range loop
         declare
            P : constant Positive := Full (I);
         begin
            L.Direction (Text, Seeds, Loc, P);
            A (I) := (Text (P), F.L_Type (Text, P), L.Source (Text, Loc, P));
         end;
         pragma
           Loop_Invariant
             (for all R in 1 .. I =>
                A (R).Letter = Text (Full (R))
                and then A (R).Forward = F.L_Type (Text, Full (R))
                and then A (R).Source <= A'Last
                and then A (R).Source = L.Source (Text, Loc, Full (R)));
      end loop;
      for I in A'Range loop
         for J in I + 1 .. A'Last loop
            Pair (Full (I), Full (J));
            To_Record (A (I), A (J));
            pragma
              Loop_Invariant
                (for all K in I + 1 .. J => S.In_Order (A (I), A (K)));
         end loop;
         pragma
           Loop_Invariant
             (for all H in 1 .. I =>
                (for all K in H + 1 .. A'Last => S.In_Order (A (H), A (K))));
      end loop;
      pragma Assert (S.Ordered (A));
      return A;
   end Build;

   procedure Bounds
     (Text : Numbers;
      Loc  : Slots;
      Full : Positions;
      A    : S.Insertions;
      C    : Positive)
   is
      Lo : constant Natural := F.Through (Text, 1, C - 1);
      Hi : constant Natural := F.Through (Text, 1, C);
   begin
      L.Through_Order (Text, 1, C - 1, C);
      for I in A'Range loop
         L.Bucket (Text, Full (I));
         if A (I).Letter < C then
            L.Through_Order (Text, 1, A (I).Letter, C - 1);
         elsif A (I).Letter > C then
            L.Through_Order (Text, 1, C, A (I).Letter - 1);
         end if;
         pragma
           Loop_Invariant
             (for all R in 1 .. I =>
                ((R in Lo + 1 .. Hi) = (A (R).Letter = C)));
      end loop;
   end Bounds;

   procedure Unique_Write
     (Text       : Numbers;
      Seeds, Loc : Slots;
      Full       : Positions;
      A          : S.Insertions;
      Forward    : Boolean;
      Time       : Natural)
   is
      P : constant Natural := Output (Text, Seeds, Full, Forward, Time);
   begin
      if Time = 0 then
         L.Direction (Text, Seeds, Loc, Text'Last);
      elsif Forward then
         L.Forward_Read (Text, Seeds, Loc, Full, Time);
      else
         L.Backward_Read (Text, Seeds, Loc, Full, Time);
      end if;
      pragma
        Assert
          (if P > 0
             then
               A (L.Row (Text, P)).Forward = Forward
               and then A (L.Row (Text, P)).Source = Time);
      for R in A'Range loop
         declare
            Q : constant Positive := Full (R);
         begin
            if A (R).Forward = Forward and then A (R).Source = Time then
               if Q = Text'Last then
                  pragma Assert (Time = 0);
               elsif Forward then
                  L.Forward_Write (Text, Seeds, Loc, Full, Q);
               else
                  L.Backward_Write (Text, Seeds, Loc, Full, Q);
               end if;
               pragma Assert (P = Q);
            end if;
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                ((A (J).Forward = Forward and then A (J).Source = Time)
                 = (P > 0 and then L.Row (Text, P) = J)));
      end loop;
   end Unique_Write;
end BWT_Induced.Suffixes.Fast.Events;
