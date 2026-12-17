package Permutations
  with SPARK_Mode, Pure, Always_Terminates
is
   Capacity : constant := 100;

   function Ordered (S : String) return Boolean
   is (for all I in S'Range => (for all J in S'First .. I => S (J) <= S (I)))
   with Ghost;

   function Count (S : String; N : Natural; X : Character) return Natural
   is (if N = 0 then 0 else Count (S, N - 1, X) + Boolean'Pos (S (N) = X))
   with
     Ghost,
     Pre                => S'First = 1 and N <= S'Length,
     Post               => Count'Result <= N,
     Subprogram_Variant => (Decreases => N);

   function Same_Values (A, B : String) return Boolean
   is (A'Length = B'Length
       and then (for all X in Character =>
                   Count (A, A'Length, X) = Count (B, B'Length, X)))
   with Ghost, Pre => A'First = 1 and B'First = 1;

   procedure Unique (A, B : String)
   with
     Ghost,
     Pre  =>
       A'First = 1
       and then B'First = 1
       and then Ordered (A)
       and then Ordered (B)
       and then Same_Values (A, B),
     Post => A = B;

   procedure Selection (S : in out String)
   with
     Pre  => S'First = 1 and S'Length <= Capacity,
     Post => Ordered (S) and then Same_Values (S'Old, S);

   procedure Bubble (S : in out String)
   with
     Pre  => S'First = 1 and S'Length <= Capacity,
     Post => Ordered (S) and then Same_Values (S'Old, S);

   procedure Agree (A : out String; B : in out String)
   with
     Pre  =>
       A'First = 1
       and B'First = 1
       and A'Length <= Capacity
       and A'Length = B'Length,
     Post => A = B;

   procedure Idempotent (S : in out String)
   with
     Pre  => S'First = 1 and S'Length <= Capacity and Ordered (S),
     Post => S = S'Old;
end Permutations;
