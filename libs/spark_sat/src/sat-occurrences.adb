package body SAT.Occurrences
  with SPARK_Mode
is
   --  Use one bucket per occurrence, even when only a few of the
   --  declared variable IDs are used. Equal signed literals necessarily
   --  share a bucket. Extra candidates from collisions are harmless.
   function Bucket (L : Literal; Size : Positive) return Positive
   is (1 + (2 * (abs L - 1) + Boolean'Pos (L < 0)) mod Size)
   with Post => Bucket'Result <= Size;

   --  Bound holds the cumulative end of each bucket.
   function Before (A : Offsets; B : Positive) return Natural
   is (if B = 1 then 0 else A (B - 1))
   with Pre => A'First = 1 and B <= A'Last;

   function First (T : Table; L : Literal) return Positive
   is (if T.Total = 0
       then 1
       else 1 + Natural'Min (T.Total, Before (T.Bound, Bucket (L, T.Total))));

   function Last (T : Table; L : Literal) return Natural
   is (if T.Total = 0
       then 0
       else Natural'Min (T.Total, T.Bound (Bucket (L, T.Total))));

   function Clause_Id (T : Table; K : Positive) return Positive
   is (T.Rows (K));

   function Lookup (T : Table; L : Literal; C : Positive) return Natural is
   begin
      for K in First (T, L) .. Last (T, L) loop
         if Clause_Id (T, K) = C then
            return K;
         end if;
         pragma
           Loop_Invariant
             (for all J in First (T, L) .. K => Clause_Id (T, J) /= C);
      end loop;
      return 0;
   end Lookup;

   --  Count and Through count, respectively, the entries in bucket
   --  B and in buckets 1 through B among the first I occurrences.
   function Count (L : Literal_Array; I : Natural; B : Positive) return Natural
   is (if I = 0
       then 0
       else Count (L, I - 1, B) + Boolean'Pos (Bucket (L (I), L'Last) = B))
   with
     Ghost,
     Pre                => L'First = 1 and then I <= L'Last,
     Post               => Count'Result <= I,
     Subprogram_Variant => (Decreases => I);

   function Through (L : Literal_Array; I, B : Natural) return Natural
   is (if I = 0
       then 0
       else Through (L, I - 1, B) + Boolean'Pos (Bucket (L (I), L'Last) <= B))
   with
     Ghost,
     Pre                => L'First = 1 and then I <= L'Last,
     Post               =>
       Through'Result <= I and (if B = 0 then Through'Result = 0),
     Subprogram_Variant => (Decreases => I);

   --  A difference of cumulative counts gives the size of one bucket.
   procedure Width (L : Literal_Array; B : Positive)
   with
     Ghost,
     Pre  => L'First = 1 and L'Last in B .. Max_Literals,
     Post =>
       Through (L, L'Last, B)
       = Through (L, L'Last, B - 1) + Count (L, L'Last, B)
   is
   begin
      for I in L'Range loop
         pragma
           Loop_Invariant
             (Through (L, I, B) = Through (L, I, B - 1) + Count (L, I, B));
      end loop;
   end Width;

   procedure Prefix_Bound (L : Literal_Array; I : Positive; B : Positive)
   with
     Ghost,
     Pre  => L'First = 1 and I <= L'Last,
     Post => Count (L, I, B) <= Count (L, L'Last, B)
   is
   begin
      for J in I .. L'Last loop
         pragma Loop_Invariant (Count (L, I, B) <= Count (L, J, B));
      end loop;
   end Prefix_Bound;

   --  Every bucket owns a disjoint interval with one slot per occurrence.
   function Layout (L : Literal_Array; A : Offsets) return Boolean
   is (for all B in A'Range =>
         A (B) <= L'Last
         and then A (B) = Before (A, B) + Count (L, L'Last, B)
         and then (for all D in 1 .. B - 1 => A (D) <= Before (A, B)))
   with
     Ghost,
     Pre =>
       L'First = 1
       and L'Last in 0 .. Max_Literals
       and A'First = 1
       and A'Last = L'Last;

   procedure Histogram (L : Literal_Array; A : out Offsets)
   with
     Pre  =>
       L'First = 1
       and L'Last in 0 .. Max_Literals
       and A'First = 1
       and A'Last = L'Last,
     Post => Layout (L, A)
   is
      Acc : Natural := 0;
   begin
      A := [others => 0];
      for I in L'Range loop
         declare
            B : constant Positive := Bucket (L (I), L'Last);
         begin
            A (B) := A (B) + 1;
         end;
         pragma
           Loop_Invariant (for all D in A'Range => A (D) = Count (L, I, D));
      end loop;
      for B in A'Range loop
         pragma Loop_Invariant (Acc = Through (L, L'Last, B - 1));
         pragma Loop_Invariant (Acc = Before (A, B));
         pragma
           Loop_Invariant
             (for all D in B .. A'Last => A (D) = Count (L, L'Last, D));
         pragma
           Loop_Invariant
             (for all D in 1 .. B - 1 =>
                A (D) <= Acc
                and then A (D) = Before (A, D) + Count (L, L'Last, D)
                and then (for all E in 1 .. D - 1 => A (E) <= Before (A, D)));
         Width (L, B);
         Acc := Acc + A (B);
         A (B) := Acc;
      end loop;
   end Histogram;

   procedure Build (T : out Table; Literals : Literal_Array; Ends : End_Array)
   is
   begin
      Histogram (Literals, T.Bound);
      T.Rows := [others => 1];
      declare
         Limits            : constant Offsets (Literals'Range) := T.Bound
         with Ghost;
         Owners, Positions : Indices (Literals'Range) := [others => 1]
         with Ghost;
         Done              : Natural := 0
         with Ghost;

         --  Bound advances as occurrences are assigned to slots.
         --  Limits stores the original cumulative ends in ghost code.
         function Filled (N : Natural) return Boolean
         is (for all B in Limits'Range =>
               T.Bound (B) <= Limits (B)
               and T.Bound (B) = Before (Limits, B) + Count (Literals, N, B))
         with
           Ghost,
           Pre =>
             N <= T.Total
             and T.Total = Literals'Last
             and Literals'First = 1
             and T.Total <= Max_Literals;

         function Setup return Boolean
         is (Valid (T.Variables, Literals, Ends)
             and then Literals'Last = T.Total
             and then Layout (Literals, Limits))
         with Ghost;

         --  Positions witnesses the slot assigned to each occurrence.
         --  Owners records the corresponding clause number.
         function Complete (N : Natural) return Boolean
         is (Filled (N)
             and then (for all V of T.Bound => V <= T.Total)
             and then (for all V of T.Rows => V in Ends'Range)
             and then (for all J in 1 .. N =>
                         Positions (J)
                         in Before (Limits, Bucket (Literals (J), T.Total))
                          + 1
                          .. T.Bound (Bucket (Literals (J), T.Total))
                         and then T.Rows (Positions (J)) = Owners (J)))
         with Ghost, Pre => Setup and then N <= T.Total;

         procedure Add (I, C : Positive)
         with
           Pre  =>
             Setup
             and then I <= T.Total
             and then C <= Ends'Last
             and then Complete (I - 1),
           Post =>
             Setup
             and then Complete (I)
             and then Owners (I) = C
             and then (for all J in 1 .. I - 1 => Owners (J) = Owners'Old (J))
         is
            B : constant Positive := Bucket (Literals (I), T.Total);
            K : constant Positive := T.Bound (B) + 1;
         begin
            pragma Assert (Filled (I - 1));
            Prefix_Bound (Literals, I, B);
            pragma
              Assert (Count (Literals, I, B) = Count (Literals, I - 1, B) + 1);
            pragma Assert (K in Before (Limits, B) + 1 .. Limits (B));
            pragma
              Assert
                (for all D in 1 .. B - 1 => Limits (D) <= Before (Limits, B));
            pragma
              Assert
                (for all D in B + 1 .. T.Total =>
                   Limits (B) <= Before (Limits, D));
            pragma
              Assert
                (for all D in Limits'Range =>
                   K not in Before (Limits, D) + 1 .. T.Bound (D));
            pragma Assert (for all J in 1 .. I - 1 => Positions (J) /= K);
            T.Bound (B) := K;
            pragma
              Assert
                (for all D in Limits'Range =>
                   T.Bound (D) = Before (Limits, D) + Count (Literals, I, D));
            T.Rows (K) := C;
            Positions (I) := K;
            Owners (I) := C;
            pragma
              Assert
                (for all J in 1 .. I =>
                   Positions (J)
                   in Before (Limits, Bucket (Literals (J), T.Total))
                    + 1
                    .. T.Bound (Bucket (Literals (J), T.Total))
                   and then T.Rows (Positions (J)) = Owners (J));
         end Add;
      begin
         --  Initially the next free slot in each bucket is its first.
         for B in reverse T.Bound'Range loop
            T.Bound (B) := Before (T.Bound, B);
            pragma
              Loop_Invariant
                (for all D in B .. T.Total =>
                   T.Bound (D) = Before (Limits, D));
            pragma
              Loop_Invariant
                (for all D in 1 .. B - 1 => T.Bound (D) = Limits (D));
         end loop;
         pragma Assert (Complete (0));
         for C in Ends'Range loop
            for I in Start (Ends, C) .. Ends (C) loop
               pragma Assert (Done = I - 1);
               Add (I, C);
               Done := I;
               pragma Loop_Invariant (Done = I and then Complete (Done));
               pragma
                 Loop_Invariant
                   (for all D in 1 .. C - 1 =>
                      Ends (D) < I
                      and then (for all J in Start (Ends, D) .. Ends (D) =>
                                  Owners (J) = D));
               pragma
                 Loop_Invariant
                   (for all J in Start (Ends, C) .. I => Owners (J) = C);
            end loop;
            pragma
              Assert
                (for all D in 1 .. C - 1 =>
                   Ends (D) <= Done
                   and then (for all J in Start (Ends, D) .. Ends (D) =>
                               Owners (J) = D));
            pragma
              Assert
                (for all J in Start (Ends, C) .. Ends (C) => Owners (J) = C);
            pragma Loop_Invariant (Done = Ends (C) and then Complete (Done));
            pragma
              Loop_Invariant
                (for all D in 1 .. C =>
                   Ends (D) <= Done
                   and then (for all J in Start (Ends, D) .. Ends (D) =>
                               Owners (J) = D));
         end loop;
         pragma Assert (Done = T.Total);
         pragma Assert (T.Bound = Limits);
         declare
            --  Replace the construction witnesses by lookups in the
            --  finished table. The witnesses are discarded on return.
            procedure Check
            with
              Ghost,
              Pre  =>
                Setup
                and then Complete (T.Total)
                and then T.Bound = Limits
                and then (for all C in Ends'Range =>
                            (for all I in Start (Ends, C) .. Ends (C) =>
                               Owners (I) = C)),
              Post => Indexed (T, Literals, Ends)
            is
            begin
               for C in Ends'Range loop
                  for I in Start (Ends, C) .. Ends (C) loop
                     pragma
                       Assert
                         (Owners (I) = C
                            and then Positions (I)
                                     in Before
                                          (Limits,
                                           Bucket (Literals (I), T.Total))
                                      + 1
                                      .. T.Bound
                                           (Bucket (Literals (I), T.Total))
                            and then T.Rows (Positions (I)) = Owners (I));
                     pragma
                       Assert
                         (Positions (I)
                          in First (T, Literals (I))
                           .. Last (T, Literals (I)));
                     pragma Assert (Clause_Id (T, Positions (I)) = C);
                     pragma Assert (Lookup (T, Literals (I), C) /= 0);
                     pragma
                       Loop_Invariant
                         (for all J in Start (Ends, C) .. I =>
                            Lookup (T, Literals (J), C)
                            in First (T, Literals (J))
                             .. Last (T, Literals (J))
                            and then Clause_Id (T, Lookup (T, Literals (J), C))
                                     = C);
                  end loop;
                  pragma
                    Loop_Invariant
                      (for all D in 1 .. C =>
                         (for all I in Start (Ends, D) .. Ends (D) =>
                            Lookup (T, Literals (I), D)
                            in First (T, Literals (I))
                             .. Last (T, Literals (I))
                            and then Clause_Id (T, Lookup (T, Literals (I), D))
                                     = D));
               end loop;
            end Check;
         begin
            Check;
         end;
      end;
   end Build;
end SAT.Occurrences;
