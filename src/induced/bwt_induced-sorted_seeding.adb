with BWT_Induced.Packing;

package body BWT_Induced.Sorted_Seeding
  with SPARK_Mode
is
   procedure Count_Bound
     (Text : Symbols; Marks, Tags : Numbers; C, K : Natural; Exact : Boolean)
   with
     Ghost,
     Pre                =>
       Model.Seed_Input (Text, Marks)
       and then Model.Seed_Input (Text, Tags)
       and then C < BWT.Max_Length
       and then K <= Text'Length
       and then (for all P in Text'Range =>
                   (if Tags (P) > 0
                    then
                      (if Exact
                       then Symbol'Pos (Text (P)) = C and then Marks (P) > 0
                       else Symbol'Pos (Text (P)) <= C))),
     Post               =>
       Packing.Count (Tags, K)
       <= (if Exact
           then Model.Count_Marked (Text, Marks, C, K)
           else Model.Count_Less (Text, C + 1, K)),
     Subprogram_Variant => (Decreases => K)
   is
   begin
      if K > 0 then
         Count_Bound (Text, Marks, Tags, C, K - 1, Exact);
      end if;
   end Count_Bound;

   procedure Capacity
     (Text            : Symbols;
      Marks, Original : Numbers;
      L, R            : Positive;
      C               : Natural;
      Exact           : Boolean)
   with
     Ghost,
     Pre  =>
       Prefix (Text, Marks, Original, R)
       and then L <= R
       and then C < BWT.Max_Length
       and then (for all I in L .. R =>
                   (if Exact
                    then Symbol'Pos (Text (Original (I))) = C
                    else Symbol'Pos (Text (Original (I))) <= C)),
     Post =>
       R - L + 1
       <= (if Exact
           then Model.Count_Marked (Text, Marks, C, Text'Length)
           else Model.Count_Less (Text, C + 1, Text'Length))
   is
      Tags  : Numbers (Text'Range) := (others => 0);
      Slice : Numbers (Text'Range) := (others => 0);
      --  Save the inverse alongside the slice so both membership directions have witnesses.
      Rank  : Numbers (Text'Range) := (others => 0);
   begin
      for K in 1 .. R - L + 1 loop
         declare
            P : constant Positive := Original (L + (K - 1));
         begin
            Tags (P) := 1;
            Rank (P) := K;
            Slice (K) := P;
         end;
         pragma
           Loop_Invariant
             (for all I in 1 .. K =>
                Slice (I) = Original (L + (I - 1))
                and then Tags (Slice (I)) > 0
                and then Rank (Slice (I)) = I);
         pragma
           Loop_Invariant
             (for all P in Text'Range =>
                (if Tags (P) > 0
                 then
                   Rank (P) in 1 .. K
                   and then Slice (Rank (P)) = P
                   and then Marks (P) > 0
                   and then (if Exact
                             then Symbol'Pos (Text (P)) = C
                             else Symbol'Pos (Text (P)) <= C)));
      end loop;
      pragma
        Assert
          (for all P in Text'Range =>
             (if Tags (P) > 0
              then (for some I in 1 .. R - L + 1 => Slice (I) = P)));
      Packing.Count_Seeds (Tags, Slice, R - L + 1);
      Count_Bound (Text, Marks, Tags, C, Text'Length, Exact);
   end Capacity;

   function Location
     (Text : Symbols; Marks, Bounds, Original : Numbers; I, S : Positive)
      return Boolean
   is (S in I .. Text'Length
       and then Placing.In_Bucket (Text, Bounds, Original (I), S)
       and then S
                + Model.Count_Marked
                    (Text,
                     Marks,
                     Symbol'Pos (Text (Original (I))),
                     Text'Length)
                >= Bounds (Symbol'Pos (Text (Original (I))) + 2))
   with
     Ghost,
     Pre =>
       Model.Seed_Input (Text, Marks)
       and then Placing.Buckets (Text, Bounds)
       and then I in Original'Range
       and then Original (I) in Text'Range;

   procedure Destinations
     (Text                    : Symbols;
      Marks, Bounds, Original : Numbers;
      M                       : Natural;
      Slot                    : out Numbers)
   with
     Ghost,
     Pre  =>
       Prefix (Text, Marks, Original, M)
       and then Placing.Buckets (Text, Bounds)
       and then Slot'First = 1
       and then Slot'Length = M,
     Post =>
       (for all I in Slot'Range =>
          Slot (I) > 0
          and then Location (Text, Marks, Bounds, Original, I, Slot (I))
          and then Slot (I) + 1
                   = (if I = M
                        or else Text (Original (I)) /= Text (Original (I + 1))
                      then Bounds (Symbol'Pos (Text (Original (I))) + 2)
                      else Slot (I + 1)))
       and then (for all I in Slot'Range =>
                   (for all J in I + 1 .. M => Slot (I) < Slot (J)))
   is
      Last : Natural := M;
   begin
      Slot := (others => 0);
      for I in reverse 1 .. M loop
         declare
            C : constant Natural := Symbol'Pos (Text (Original (I)));
         begin
            if I = M or else Text (Original (I)) /= Text (Original (I + 1))
            then
               Last := I;
            end if;
            pragma
              Assert
                (Last in I .. M
                   and then (for all K in I .. Last =>
                               Symbol'Pos (Text (Original (K))) = C));
            pragma
              Assert
                (for all K in 1 .. Last =>
                   Symbol'Pos (Text (Original (K))) <= C);
            Capacity (Text, Marks, Original, 1, Last, C, False);
            Capacity (Text, Marks, Original, I, Last, C, True);
            Model.Count_Successor (Text, C, Text'Length);
            Slot (I) := Bounds (C + 2) - (Last - I + 1);
            pragma
              Assert
                (Slot (I) + 1
                   = (if I = M
                        or else Text (Original (I)) /= Text (Original (I + 1))
                      then Bounds (C + 2)
                      else Slot (I + 1)));
            if I < M and then Text (Original (I)) /= Text (Original (I + 1))
            then
               Model.Count_Bounds
                 (Text,
                  C + 1,
                  Symbol'Pos (Text (Original (I + 1))),
                  Text'Length);
            end if;
            pragma Assert (if I < M then Slot (I) < Slot (I + 1));
         end;
         pragma
           Loop_Invariant
             (Last in I .. M
                and then (for all K in I .. Last =>
                            Text (Original (K)) = Text (Original (I))));
         pragma
           Loop_Invariant
             (Slot (I) + (Last - I + 1)
                = Bounds (Symbol'Pos (Text (Original (I))) + 2));
         pragma
           Loop_Invariant
             (for all K in I .. M =>
                Slot (K) > 0
                and then Location
                           (Text, Marks, Bounds, Original, K, Slot (K)));
         pragma
           Loop_Invariant
             (for all K in I .. M =>
                Slot (K) + 1
                = (if K = M
                     or else Text (Original (K)) /= Text (Original (K + 1))
                   then Bounds (Symbol'Pos (Text (Original (K))) + 2)
                   else Slot (K + 1)));
         pragma
           Loop_Invariant
             (for all K in I .. M =>
                (for all J in K + 1 .. M => Slot (K) < Slot (J)));
      end loop;
   end Destinations;

   procedure Seed
     (Text                : Symbols;
      Ends, Marks, Bounds : Numbers;
      M                   : Natural;
      SA                  : in out Numbers;
      Cursor              : out Numbers)
   is
      Original : constant Numbers := SA
      with Ghost;
      Slot     : Numbers (1 .. M)
      with Ghost;
      Owner    : Numbers (SA'Range) := (others => 0)
      with Ghost;
   begin
      Destinations (Text, Marks, Bounds, Original, M, Slot);
      for I in M + 1 .. SA'Last loop
         SA (I) := 0;
         pragma Loop_Invariant (for all K in M + 1 .. I => SA (K) = 0);
         pragma Loop_Invariant (for all K in 1 .. M => SA (K) = Original (K));
      end loop;
      Cursor := Bounds;
      for I in reverse 1 .. M loop
         declare
            P : constant Positive := SA (I);
            B : constant Positive := Symbol'Pos (Text (P)) + 2;
         begin
            pragma Assert (P = Original (I));
            pragma
              Assert
                (if I < M then B <= Symbol'Pos (Text (Original (I + 1))) + 2);
            pragma
              Assert
                (if I = M or else Text (P) /= Text (Original (I + 1))
                   then Cursor (B) = Bounds (B)
                   else Cursor (B) = Slot (I + 1));
            pragma Assert (Cursor (B) = Slot (I) + 1);
            SA (I) := 0;
            pragma
              Assert
                (for all S in I .. SA'Last =>
                   (if SA (S) > 0
                    then
                      Owner (S) in I + 1 .. M
                      and then Slot (Owner (S)) = S
                      and then SA (S) = Original (Owner (S))));
            pragma
              Assert
                (for all C in Bounds'Range =>
                   (if C < B then Cursor (C) = Bounds (C)));
            Cursor (B) := Cursor (B) - 1;
            SA (Cursor (B)) := P;
            Owner (Cursor (B)) := I;
         end;
         pragma
           Loop_Invariant
             (Cursor (Symbol'Pos (Text (Original (I))) + 2) = Slot (I));
         pragma
           Loop_Invariant
             (for all B in Bounds'Range =>
                (if B < Symbol'Pos (Text (Original (I))) + 2
                 then Cursor (B) = Bounds (B)));
         pragma
           Loop_Invariant (for all K in 1 .. I - 1 => SA (K) = Original (K));
         pragma
           Loop_Invariant
             (for all K in I .. M => SA (Slot (K)) = Original (K));
         pragma
           Loop_Invariant
             (for all S in I .. SA'Last =>
                (if SA (S) > 0
                 then
                   Owner (S) in I .. M
                   and then Slot (Owner (S)) = S
                   and then SA (S) = Original (Owner (S))));
      end loop;
      pragma
        Assert
          (for all S in SA'Range =>
             (if SA (S) > 0
              then
                Owner (S) in 1 .. M
                and then Slot (Owner (S)) = S
                and then SA (S) = Original (Owner (S))));
      pragma
        Assert
          (for all I in 1 .. M =>
             (for some S in SA'Range => SA (S) = Original (I)));
      pragma
        Assert
          (for all P in Text'Range =>
             (if Marks (P) > 0 then (for some S in SA'Range => SA (S) = P)));
      pragma
        Assert
          (for all S in SA'Range =>
             (if SA (S) > 0
              then Location (Text, Marks, Bounds, Original, Owner (S), S)));
      pragma
        Assert
          (for all S in SA'Range =>
             (if SA (S) > 0
              then
                S
                + Model.Count_Marked
                    (Text, Marks, Symbol'Pos (Text (SA (S))), Text'Length)
                >= Bounds (Symbol'Pos (Text (SA (S))) + 2)));
      pragma Assert (Partial_Permutation (SA));
      pragma
        Assert
          (for all I in SA'Range =>
             (for all J in I + 1 .. SA'Last =>
                (if SA (I) > 0 and then SA (J) > 0
                 then Owner (I) < Owner (J))));
   end Seed;
end BWT_Induced.Sorted_Seeding;
