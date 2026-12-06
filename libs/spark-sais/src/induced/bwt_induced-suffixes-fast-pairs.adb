package body BWT_Induced.Suffixes.Fast.Pairs
  with SPARK_Mode
is
   procedure Same_Order (Before, After : Slots; Lo, Hi : Integer) is
   begin
      null;
   end Same_Order;

   --  Insertion sort has just moved the smaller key to the left of its
   --  predecessor. The untouched tail is already in ascending order.
   procedure Ordered_Pair_And_Tail (K : Slots; I, H : Positive)
   with
     Ghost,
     Pre  =>
       I > K'First
       and then I <= H
       and then H <= K'Last
       and then H < Integer'Last
       and then K (I - 1) <= K (I)
       and then (for all J in I + 1 .. H => K (I) <= K (J))
       and then Ascending (K, I + 1, H),
     Post => Ascending (K, I - 1, H)
   is
   begin
      pragma Assert (for all J in I .. H => K (I - 1) <= K (J));
      pragma Assert (Ascending (K, I, H));
   end Ordered_Pair_And_Tail;

   procedure Sort (A, K : in out Slots) is
      Base_A : constant Slots (A'Range) := A
      with Ghost;
      Base_K : constant Slots (A'Range) := K
      with Ghost;
      --  Mutually inverse maps witness preservation of each original pair.
      Id     : Slots (A'Range) := [for I in A'Range => I]
      with Ghost;
      Back   : Slots (A'Range) := Id
      with Ghost;

      function Stored return Boolean
      is (A'First = K'First
          and then A'Last = K'Last
          and then A'Last < BWT.Max_Length
          and then A'Length > 0
          and then (for all I in A'Range =>
                      Id (I) in A'Range
                      and then Back (I) in A'Range
                      and then Back (Id (I)) = I
                      and then Id (Back (I)) = I
                      and then A (I) = Base_A (Id (I))
                      and then K (I) = Base_K (Id (I))))
      with Ghost;

      procedure Unique_Row (I : Positive)
      with
        Ghost,
        Pre  => Stored and then I in A'Range and then Distinct (Base_A),
        Post => (for all J in I + 1 .. A'Last => A (J) /= A (I))
      is
      begin
         for J in I + 1 .. A'Last loop
            pragma Assert (Id (I) /= Id (J));
            pragma Assert (Base_A (Id (I)) /= Base_A (Id (J)));
            pragma Loop_Invariant (for all Y in I + 1 .. J => A (Y) /= A (I));
         end loop;
      end Unique_Row;

      procedure Unique_Through (Last : Integer)
      with
        Ghost,
        Pre                =>
          Stored
          and then Distinct (Base_A)
          and then Last in A'First - 1 .. A'Last,
        Post               =>
          (for all X in A'First .. Last =>
             (for all Y in X + 1 .. A'Last => A (Y) /= A (X))),
        Subprogram_Variant => (Decreases => Last)
      is
      begin
         if Last in A'Range then
            Unique_Through (Last - 1);
            Unique_Row (Last);
         end if;
      end Unique_Through;

      function Bounded (Lo, Hi : Positive; Min, Max : Integer) return Boolean
      is (for all I in Lo .. Hi => K (I) in Min .. Max)
      with Ghost, Pre => Lo >= K'First and then Hi <= K'Last;

      procedure Swap (I, J : Positive)
      with
        Inline,
        Pre  => Stored and then I in A'Range and then J in A'Range,
        Post =>
          Stored
          and then K (I) = K'Old (J)
          and then K (J) = K'Old (I)
          and then (for all X in A'Range =>
                      (if X /= I and then X /= J then K (X) = K'Old (X)))
      is
         V   : constant Integer := A (I);
         Key : constant Integer := K (I);
         Src : constant Integer := Id (I)
         with Ghost;
      begin
         A (I) := A (J);
         K (I) := K (J);
         A (J) := V;
         K (J) := Key;
         Id (I) := Id (J);
         Id (J) := Src;
         Back (Id (I)) := I;
         Back (Id (J)) := J;
      end Swap;

      procedure Range_Sort
        (Lo, Hi : Positive; Min, Max : Integer; Depth : Natural)
      with
        Always_Terminates,
        Pre                =>
          Stored
          and then Lo in A'Range
          and then Hi in Lo .. A'Last
          and then Bounded (Lo, Hi, Min, Max),
        Post               =>
          Stored
          and then Bounded (Lo, Hi, Min, Max)
          and then Ascending (K, Lo, Hi)
          and then (for all X in K'Range =>
                      (if X not in Lo .. Hi then K (X) = K'Old (X))),
        Subprogram_Variant => (Decreases => Hi - Lo)
      is
         I : Integer := Lo;
         J : Integer := Hi;
      begin
         if Hi - Lo < 12 or else Depth = 0 then
            for H in Lo + 1 .. Hi loop
               pragma
                 Loop_Invariant (Stored and then Bounded (Lo, Hi, Min, Max));
               pragma Loop_Invariant (Ascending (K, Lo, H - 1));
               pragma
                 Loop_Invariant
                   (for all X in K'Range =>
                      (if X not in Lo .. Hi then K (X) = K'Loop_Entry (X)));
               I := H;
               loop
                  pragma Loop_Invariant (I in Lo .. H);
                  pragma
                    Loop_Invariant
                      (Stored and then Bounded (Lo, Hi, Min, Max));
                  pragma Loop_Invariant (Ascending (K, Lo, I - 1));
                  pragma Loop_Invariant (Ascending (K, I, H));
                  pragma
                    Loop_Invariant
                      (for all X in Lo .. I - 1 =>
                         (for all Y in I + 1 .. H => K (X) <= K (Y)));
                  pragma
                    Loop_Invariant
                      (for all X in K'Range =>
                         (if X not in Lo .. Hi then K (X) = K'Loop_Entry (X)));
                  pragma Loop_Variant (Decreases => I);
                  exit when I = Lo or else K (I - 1) <= K (I);
                  declare
                     Before : constant Slots := K
                     with Ghost;
                  begin
                     pragma
                       Assert (for all Y in I + 1 .. H => K (I - 1) <= K (Y));
                     Swap (I, I - 1);
                     Same_Order (Before, K, I + 1, H);
                     pragma Assert (for all Y in I + 1 .. H => K (I) <= K (Y));
                     pragma Assert (K (I - 1) <= K (I));
                     Ordered_Pair_And_Tail (K, I, H);
                  end;
                  I := I - 1;
               end loop;
               pragma Assert (Ascending (K, Lo, H));
            end loop;
         else
            declare
               Mid     : constant Positive := Lo + (Hi - Lo) / 2;
               Pivot   : constant Integer := K (Mid);
               Started : Boolean := False
               with Ghost;
            begin
               loop
                  pragma Loop_Invariant (I in Lo .. J and then J <= Hi);
                  pragma
                    Loop_Invariant
                      (if Started
                         then I > Lo and then J < Hi
                         else I = Lo and then J = Hi and then K (Mid) = Pivot);
                  pragma
                    Loop_Invariant
                      (Stored and then Bounded (Lo, Hi, Min, Max));
                  pragma
                    Loop_Invariant
                      (for all X in Lo .. I - 1 => K (X) <= Pivot);
                  pragma
                    Loop_Invariant
                      (for all X in J + 1 .. Hi => K (X) >= Pivot);
                  pragma
                    Loop_Invariant (for some X in I .. Hi => K (X) >= Pivot);
                  pragma
                    Loop_Invariant (for some X in Lo .. J => K (X) <= Pivot);
                  pragma
                    Loop_Invariant
                      (for all X in K'Range =>
                         (if X not in Lo .. Hi then K (X) = K'Loop_Entry (X)));
                  pragma Loop_Variant (Increases => I);
                  while K (I) < Pivot loop
                     pragma
                       Loop_Invariant
                         (I in I'Loop_Entry .. Hi and then I >= Lo);
                     pragma
                       Loop_Invariant
                         (for some X in I .. Hi => K (X) >= Pivot);
                     pragma
                       Loop_Invariant
                         (for all X in Lo .. I - 1 => K (X) <= Pivot);
                     pragma
                       Loop_Invariant
                         (if not Started then I <= Mid else I > Lo);
                     pragma Loop_Variant (Increases => I);
                     I := I + 1;
                  end loop;
                  while K (J) > Pivot loop
                     pragma Loop_Invariant (J in Lo .. Hi);
                     pragma
                       Loop_Invariant
                         (for some X in Lo .. J => K (X) <= Pivot);
                     pragma
                       Loop_Invariant
                         (for all X in J + 1 .. Hi => K (X) >= Pivot);
                     pragma
                       Loop_Invariant
                         (if not Started then J >= Mid else J < Hi);
                     pragma Loop_Variant (Decreases => J);
                     J := J - 1;
                  end loop;
                  exit when I > J;
                  Swap (I, J);
                  I := I + 1;
                  J := J - 1;
                  Started := True;
                  exit when I > J;
               end loop;
               pragma Assert (Lo < I and then J < Hi);
               pragma Assert (for all X in Lo .. I - 1 => K (X) <= Pivot);
               pragma Assert (for all X in J + 1 .. Hi => K (X) >= Pivot);
               if J > Lo then
                  Range_Sort (Lo, J, Min, Pivot, Depth - 1);
               end if;
               pragma Assert (Ascending (K, Lo, J));
               if I < Hi then
                  declare
                     Before : constant Slots := K
                     with Ghost;
                  begin
                     Range_Sort (I, Hi, Pivot, Max, Depth - 1);
                     Same_Order (Before, K, Lo, J);
                  end;
               end if;
               pragma Assert (Ascending (K, Lo, J));
               pragma Assert (Ascending (K, I, Hi));
               pragma Assert (for all X in Lo .. J => K (X) <= Pivot);
               pragma Assert (for all X in I .. Hi => K (X) >= Pivot);
               pragma Assert (for all X in J + 1 .. I - 1 => K (X) = Pivot);
               pragma Assert (Ascending (K, Lo, Hi));
            end;
         end if;
      end Range_Sort;
   begin
      pragma Assert (Distinct (Base_A));
      --  Cap the stack even for a sequence of badly unbalanced pivots.
      --  Twice the maximum number of position bits allows balanced partitions.
      Range_Sort (A'First, A'Last, Integer'First, Integer'Last, 48);
      Unique_Through (A'Last);
      for I in A'Range loop
         pragma
           Assert
             (A (Back (I)) = Base_A (I) and then K (Back (I)) = Base_K (I));
         pragma
           Loop_Invariant
             (for all X in A'First .. I =>
                (for some Y in A'Range =>
                   Base_A (X) = A (Y) and then Base_K (X) = K (Y)));
         pragma
           Loop_Invariant
             (for all X in A'First .. I =>
                (for some Y in A'Range =>
                   A (X) = Base_A (Y) and then K (X) = Base_K (Y)));
      end loop;
   end Sort;
end BWT_Induced.Suffixes.Fast.Pairs;
