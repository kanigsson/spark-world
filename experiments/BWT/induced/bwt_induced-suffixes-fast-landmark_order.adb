with BWT_Induced.Suffixes.Fast.Layout;
with BWT.Permutations;

package body BWT_Induced.Suffixes.Fast.Landmark_Order
  with SPARK_Mode
is
   procedure Sorted_Pairs (Text : Numbers; A : Slots) is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", O.Compare);
   begin
      for J in A'Range loop
         for K in J + 1 .. A'Last loop
            if K > J + 1 then
               O.Transitive (Text, A (J), A (K - 1), A (K));
               O.Reverse_Order (Text, A (K - 1), A (K));
               pragma Assert (A (J) /= A (K));
            end if;
            pragma
              Loop_Invariant
                (for all H in J + 1 .. K =>
                   O.Compare (Text, A (J), A (H)) = O.Less);
         end loop;
         pragma
           Loop_Invariant
             (for all X in 1 .. J =>
                (for all H in X + 1 .. A'Last =>
                   O.Compare (Text, A (X), A (H)) = O.Less));
      end loop;
   end Sorted_Pairs;

   procedure From_Names (Text, Reduced : Numbers; Pos, A : Slots) is
      Map : constant Positions :=
        [for R in A'Range => Names.Signed_Row (Pos, A (R))];
   begin
      pragma Assert (for all R in A'Range => Pos (Map (R)) = A (R));
      pragma Assert (BWT.Ranks.Permutation (Map));
      declare
         Inv : constant Positions := BWT.Permutations.Inverse (Map);
      begin
         for P in 2 .. Text'Last loop
            if F.Seed (Text, P) then
               declare
                  J : constant Positive := Pos'Last - F.Seeds (Text, P + 1);
               begin
                  pragma Assert (Pos (J) = P);
                  pragma Assert (A (Inv (J)) = P);
               end;
            end if;
            pragma
              Loop_Invariant
                (for all Q in 2 .. P =>
                   (if F.Seed (Text, Q) then (for some V of A => V = Q)));
         end loop;
      end;
      for R in A'Range loop
         pragma Assert (A (R) = Pos (Map (R)));
         for S in R + 1 .. A'Last loop
            O.Finite_Order (Reduced, Map (R), Map (S));
            O.Reduce_Order (Text, Pos, Reduced, Map (R), Map (S));
            pragma Assert (O.Compare (Reduced, Map (R), Map (S)) = O.Less);
            pragma
              Assert (A (R) = Pos (Map (R)) and then A (S) = Pos (Map (S)));
            pragma Assert (O.Compare (Text, A (R), A (S)) = O.Less);
            pragma
              Loop_Invariant
                (for all J in R + 1 .. S =>
                   O.Compare (Text, A (R), A (J)) = O.Less);
         end loop;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                A (J) in Pos (1) .. Text'Last and then F.Seed (Text, A (J)));
         pragma
           Loop_Invariant
             (for all H in 1 .. R =>
                (for all J in H + 1 .. A'Last =>
                   O.Compare (Text, A (H), A (J)) = O.Less));
      end loop;
   end From_Names;

   procedure Cut_Order (Text : Numbers; First : Positive; C, High : Natural) is
   begin
      F.Population_Order (Text, First + 1, C, High, F.Seeds_Only);
   end Cut_Order;

   procedure Count_Letter (Text : Numbers; Pos : Slots; Letter : Positive) is
      First : constant Positive := Pos (1);
   begin
      F.Next_Queue_Bucket (Text, First + 1, Letter);
      F.Seed_Interval (Text, 2, First, Letter);
   end Count_Letter;

   procedure No_Extra (M : Positions; Bound : Natural)
   with
     Pre  =>
       M'First = 1
       and then Bound < BWT.Max_Length
       and then M'Last = Bound + 1
       and then (for all V of M => V <= Bound)
       and then (for all R in M'Range =>
                   (for all J in R + 1 .. M'Last => M (R) /= M (J))),
     Post => False
   is
      Short : constant Positions := M (1 .. Bound);
      Inv   : constant Positions := BWT.Permutations.Inverse (Short);
   begin
      pragma Assert (Short (Inv (M (Bound + 1))) = M (Bound + 1));
   end No_Extra;

   procedure Partition (Map : Positions; Bound : Natural)
   with
     Pre  =>
       BWT.Ranks.Permutation (Map)
       and then Bound <= Map'Last
       and then (for all R in Map'Range =>
                   (for all J in R + 1 .. Map'Last =>
                      (if Map (J) <= Bound then Map (R) <= Bound))),
     Post => (for all R in Map'Range => ((R <= Bound) = (Map (R) <= Bound)))
   is
   begin
      if Bound < Map'Last and then Map (Bound + 1) <= Bound then
         No_Extra (Map (1 .. Bound + 1), Bound);
      end if;
      if Bound > 0 and then Map (Bound) > Bound then
         declare
            Size : constant Natural := Map'Last - Bound;
            Tail : constant Positions :=
              [for J in 1 .. Size + 1 => Map (J + (Bound - 1)) - Bound];
         begin
            No_Extra (Tail, Size);
         end;
      end if;
   end Partition;

   procedure Within_Cut (Text : Numbers; Pos, A : Slots; Letter : Natural) is
      First : constant Positive := Pos (1);
      Bound : constant Natural := Cut (Text, First, Letter);
      Map   : Positions (A'Range) := [others => 1];
   begin
      F.Queue_Totals (Text, First + 1, Natural'Last);
      pragma Assert (Cut (Text, First, Natural'Last) = Pos'Last);
      Cut_Order (Text, First, Letter, Natural'Last);
      for R in A'Range loop
         declare
            P : constant Positive := A (R);
            K : constant Positive := Text (P);
         begin
            D.Bucket (Text, First, P, I.Landmarks);
            Cut_Order (Text, First, K, Natural'Last);
            Map (R) := D.Row (Text, First, P, I.Landmarks);
            if K <= Letter then
               Cut_Order (Text, First, K, Letter);
            else
               Cut_Order (Text, First, Letter, K - 1);
            end if;
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                Map (J) in A'Range
                and then Map (J) = D.Row (Text, First, A (J), I.Landmarks)
                and then ((Map (J) <= Bound) = (Text (A (J)) <= Letter)));
      end loop;
      declare
         List : constant Positions := [for R in A'Range => A (R)];
      begin
         pragma
           Assert
             (for all R in List'Range =>
                (for all J in R + 1 .. List'Last => List (R) /= List (J)));
         D.Rank_Permutation (Text, First, I.Landmarks, List, Map);
      end;
      pragma
        Assert
          (for all R in A'Range =>
             (for all J in R + 1 .. A'Last => Text (A (R)) <= Text (A (J))));
      Partition (Map, Bound);
   end Within_Cut;
   procedure Same_Seeds (Text : Numbers; Rows, Copy : Slots) is
   begin
      for P in 2 .. Text'Last loop
         if F.Seed (Text, P) then
            pragma
              Assert
                (for some R in Rows'Range =>
                   Rows (R) = P and then Copy (R) = P);
         end if;
         pragma
           Loop_Invariant
             (for all Q in 2 .. P =>
                (if F.Seed (Text, Q) then (for some V of Copy => V = Q)));
      end loop;
   end Same_Seeds;

   function Target_Rows (Text : Numbers; Pos, A : Slots) return Positions is
      Map : Positions (A'Range) := [others => 1];
   begin
      for R in A'Range loop
         declare
            C    : constant Positive := Text (A (R));
            Tail : constant Natural := F.Through (Text, 1, C);
         begin
            Within_Cut (Text, Pos, A, C);
            Within_Cut (Text, Pos, A, C - 1);
            Count_Letter (Text, Pos, C);
            F.Next_Bucket (Text, 2, C);
            pragma
              Assert
                (F.Occ (Text, 2, C, False, True)
                   <= Tail - F.Through (Text, 1, C - 1));
            Map (R) := Tail - Cut (Text, Pos (1), C) + R;
         end;
         pragma
           Loop_Invariant
             (for all J in 1 .. R =>
                (declare
                   C : constant Positive := Text (A (J));
                 begin
                   Map (J) in Text'Range
                   and then Map (J)
                            = F.Through (Text, 1, C)
                              - Cut (Text, Pos (1), C)
                              + J
                   and then Map (J)
                            in F.Through (Text, 1, C)
                             - F.Occ (Text, 2, C, False, True)
                             + 1
                             .. F.Through (Text, 1, C)
                   and then Map (J) > F.Through (Text, 1, C - 1)));
      end loop;
      for R in A'Range loop
         for J in R + 1 .. A'Last loop
            if Text (A (R)) /= Text (A (J)) then
               pragma Assert (Text (A (R)) < Text (A (J)));
               Fast.Layout.Through_Order
                 (Text, 1, Text (A (R)), Text (A (J)) - 1);
            end if;
            pragma
              Loop_Invariant (for all K in R + 1 .. J => Map (R) < Map (K));
         end loop;
         pragma
           Loop_Invariant
             (for all H in 1 .. R =>
                (for all K in H + 1 .. A'Last => Map (H) < Map (K)));
      end loop;
      return Map;
   end Target_Rows;

   function Expected
     (Text : Numbers; Pos, A : Slots; Map : Positions) return Slots
   is
      Rows  : Slots (Text'Range) := [others => 0];
      Owner : Slots (Text'Range) := [others => 0];
   begin
      for J in A'Range loop
         Rows (Map (J)) := A (J);
         Owner (Map (J)) := J;
         pragma
           Loop_Invariant
             (for all I in 1 .. J =>
                Rows (Map (I)) = A (I) and then Owner (Map (I)) = I);
         pragma
           Loop_Invariant
             (for all R in Rows'Range =>
                (if Rows (R) /= 0
                 then
                   Owner (R) in 1 .. J
                   and then Map (Owner (R)) = R
                   and then Rows (R) = A (Owner (R))));
      end loop;
      pragma Assert (Matches (A, Map, Rows));
      for R in Rows'Range loop
         for J in R + 1 .. Rows'Last loop
            if Rows (R) /= 0 and then Rows (J) /= 0 then
               pragma Assert (Owner (R) < Owner (J));
            end if;
            pragma
              Loop_Invariant
                (for all H in R + 1 .. J =>
                   (if Rows (R) /= 0 and then Rows (H) /= 0
                    then O.Compare (Text, Rows (R), Rows (H)) = O.Less));
         end loop;
         pragma
           Loop_Invariant
             (for all H in 1 .. R =>
                (for all K in H + 1 .. Rows'Last =>
                   (if Rows (H) /= 0 and then Rows (K) /= 0
                    then O.Compare (Text, Rows (H), Rows (K)) = O.Less)));
      end loop;
      for P in 2 .. Text'Last loop
         if F.Seed (Text, P) then
            pragma Assert (for some I in A'Range => Rows (Map (I)) = P);
            pragma Assert (for some R of Rows => R = P);
         end if;
         pragma
           Loop_Invariant
             (for all Q in 2 .. P =>
                (if F.Seed (Text, Q) then (for some R of Rows => R = Q)));
      end loop;
      return Rows;
   end Expected;

   procedure Slice
     (Text                       : Numbers;
      Pos, A                     : Slots;
      Map                        : Positions;
      Rows                       : Slots;
      C, Begin_Seed, Fill, Count : Positive)
   is
      Tail : constant Natural := F.Through (Text, 1, C);
      Lo   : constant Integer := Tail - Count + 1;
   begin
      Count_Letter (Text, Pos, C);
      Within_Cut (Text, Pos, A, C);
      Within_Cut (Text, Pos, A, C - 1);
      pragma Assert (Begin_Seed + Count - 1 <= A'Last);
      pragma
        Assert
          (for all J in Begin_Seed .. Begin_Seed + Count - 1 =>
             Text (A (J)) = C and then Map (J) = Lo + (J - Begin_Seed));
      pragma Assert (Map (Begin_Seed) = Lo);
      pragma
        Assert
          (for all J in Map'Range => Map (J) < Fill or else Map (J) >= Lo);
      pragma Assert (for all R in Fill .. Lo - 1 => Rows (R) = 0);
      for R in Lo .. Tail loop
         pragma Assert (Map (Begin_Seed + (R - Lo)) = R);
         pragma
           Loop_Invariant
             (for all J in Lo .. R => Rows (J) = A (Begin_Seed + (J - Lo)));
      end loop;
   end Slice;
end BWT_Induced.Suffixes.Fast.Landmark_Order;
