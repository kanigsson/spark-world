package body Permutations
  with SPARK_Mode
is
   procedure Absent (S : String; N : Natural; X : Character)
   with
     Ghost,
     Pre  =>
       S'First = 1
       and then N <= S'Length
       and then (for all K in 1 .. N => S (K) < X),
     Post => Count (S, N, X) = 0;

   procedure Absent (S : String; N : Natural; X : Character) is
   begin
      for K in 0 .. N loop
         pragma Loop_Invariant (Count (S, K, X) = 0);
      end loop;
   end Absent;

   procedure Unique (A, B : String) is
   begin
      -- Equal counts on the remaining prefixes force equal maxima.
      for I in reverse 1 .. A'Length loop
         pragma
           Loop_Invariant
             (for all X in Character => Count (A, I, X) = Count (B, I, X));
         pragma
           Loop_Invariant
             (for all K in I .. A'Last => (if K > I then A (K) = B (K)));
         if A (I) < B (I) then
            Absent (A, I, B (I));
         elsif B (I) < A (I) then
            Absent (B, I, A (I));
         end if;
         pragma Assert (A (I) = B (I));
         -- Expose both recurrences before dropping the matching pair.
         pragma
           Assert
             (for all X in Character =>
                Count (A, I, X) = Count (A, I - 1, X) + Boolean'Pos (A (I) = X)
                and Count (B, I, X)
                    = Count (B, I - 1, X) + Boolean'Pos (B (I) = X));
      end loop;
   end Unique;

   procedure Swap (S : in out String; L, R : Positive)
   with
     Pre  => S'First = 1 and S'Length <= Capacity and L <= R and R <= S'Last,
     Post =>
       (for all K in S'Range =>
          S (K) = S'Old (if K = L then R elsif K = R then L else K))
       and then Same_Values (S'Old, S);

   procedure Swap (S : in out String; L, R : Positive) is
      Before : constant String := S
      with Ghost;
      Temp   : constant Character := S (L);
   begin
      if L = R then
         return;
      end if;
      S (L) := S (R);
      S (R) := Temp;
      -- Only prefixes containing L but not R have different counts.
      for K in 0 .. S'Last loop
         pragma
           Loop_Invariant
             (for all X in Character =>
                Count (S, K, X)
                + Boolean'Pos (K in L .. R - 1 and Before (L) = X)
                = Count (Before, K, X)
                  + Boolean'Pos (K in L .. R - 1 and Before (R) = X));
      end loop;
   end Swap;

   function Maximum (S : String; Last : Positive) return Positive
   with
     Pre  => S'First = 1 and Last <= S'Last,
     Post =>
       Maximum'Result <= Last
       and then (for all K in 1 .. Last => S (K) <= S (Maximum'Result));

   function Maximum (S : String; Last : Positive) return Positive is
      Best : Positive := 1;
   begin
      for I in 1 .. Last loop
         if S (I) > S (Best) then
            Best := I;
         end if;
         pragma Loop_Invariant (Best <= I);
         pragma Loop_Invariant (for all K in 1 .. I => S (K) <= S (Best));
      end loop;
      return Best;
   end Maximum;

   procedure Selection (S : in out String) is
   begin
      for I in reverse S'Range loop
         Swap (S, Maximum (S, I), I);
         pragma Loop_Invariant (Same_Values (S'Loop_Entry, S));
         pragma
           Loop_Invariant
             (for all K in I .. S'Last =>
                (for all J in 1 .. K => S (J) <= S (K)));
      end loop;
   end Selection;

   procedure Bubble (S : in out String) is
   begin
      for I in reverse S'Range loop
         pragma Loop_Invariant (Same_Values (S'Loop_Entry, S));
         pragma
           Loop_Invariant
             (for all K in I + 1 .. S'Last =>
                (for all J in 1 .. K => S (J) <= S (K)));
         for J in 1 .. I - 1 loop
            if S (J) > S (J + 1) then
               Swap (S, J, J + 1);
            end if;
            pragma Loop_Invariant (Same_Values (S'Loop_Entry, S));
            pragma Loop_Invariant (for all K in 1 .. J => S (K) <= S (J + 1));
            pragma
              Loop_Invariant
                (for all K in I + 1 .. S'Last =>
                   (for all P in 1 .. K => S (P) <= S (K)));
         end loop;
      end loop;
   end Bubble;

   procedure Agree (A : out String; B : in out String) is
   begin
      A := B;
      Selection (A);
      Bubble (B);
      Unique (A, B);
   end Agree;

   procedure Idempotent (S : in out String) is
      Original : constant String := S
      with Ghost;
   begin
      Selection (S);
      Unique (Original, S);
   end Idempotent;
end Permutations;
