package body B_Plus_Trees
  with SPARK_Mode
is
   --  Only the two neighbors of the final cut are needed at run time.
   procedure Prove_Cut (M : Map; K : Key; N : Count)
   with
     Ghost,
     Pre  =>
       Sorted (M)
       and then N <= M.Size
       and then (N = 0 or else M.Data (N).K < K)
       and then (N = M.Size or else M.Data (N + 1).K >= K),
     Post => Is_Cut (M, K, N)
   is
   begin
      for I in reverse 1 .. N loop
         pragma Loop_Invariant (for all J in I .. N => M.Data (J).K < K);
      end loop;
      for I in N + 1 .. M.Size loop
         pragma Loop_Invariant (for all J in N + 1 .. I => M.Data (J).K >= K);
      end loop;
   end Prove_Cut;

   function Search (M : Map; K : Key; First, Last : Count) return Count
   with
     Pre  =>
       Sorted (M)
       and then First <= Last
       and then Last <= M.Size
       and then (First = 0 or else M.Data (First).K < K)
       and then (Last = M.Size or else M.Data (Last + 1).K >= K),
     Post => Is_Cut (M, K, Search'Result)
   is
      Lo : Count := First;
      Hi : Count := Last;
   begin
      while Lo < Hi loop
         pragma Loop_Invariant (Lo <= Hi and Hi <= M.Size);
         pragma Loop_Invariant (Lo = 0 or else M.Data (Lo).K < K);
         pragma Loop_Invariant (Hi = M.Size or else M.Data (Hi + 1).K >= K);
         pragma Loop_Variant (Decreases => Hi - Lo);
         declare
            Mid : constant Index := (Lo + Hi + 1) / 2;
         begin
            if M.Data (Mid).K < K then
               Lo := Mid;
            else
               Hi := Mid - 1;
            end if;
         end;
      end loop;
      Prove_Cut (M, K, Lo);
      return Lo;
   end Search;

   procedure Put
     (M : in out Map; K : Key; V : Value; Status : out Outcome; N : out Count)
   is
   begin
      N := Search (M, K, 0, M.Size);
      if At_Key (M, K, N) then
         Status := Replaced;
      elsif M.Size = Capacity then
         Status := Full;
         return;
      else
         Status := Inserted;
         M.Data (N + 2 .. M.Size + 1) := M.Data (N + 1 .. M.Size);
         M.Size := M.Size + 1;
      end if;
      M.Data (N + 1) := (K, V);
   end Put;

   procedure Delete
     (M : in out Map; K : Key; Removed : out Boolean; N : out Count) is
   begin
      N := Search (M, K, 0, M.Size);
      Removed := At_Key (M, K, N);
      if Removed then
         M.Data (N + 1 .. M.Size - 1) := M.Data (N + 2 .. M.Size);
         M.Data (M.Size) := (0, 0);
         M.Size := M.Size - 1;
      end if;
   end Delete;

   procedure Occupancy (N, P : Count)
   with
     Ghost,
     Pre  => P in 1 .. Pages (N),
     Post =>
       Boundary (N, P) - Boundary (N, P - 1)
       in (if Pages (N) = 1 then 1 else Fanout / 2) .. Fanout
   is
   begin
      null;
   end Occupancy;

   procedure Pack (M : Map; T : out Tree) is
      L : constant Count := Pages (M.Size);
   begin
      T := (Leaves => M, others => <>);
      for P in 1 .. L loop
         T.Branches (P) := M.Data (Boundary (M.Size, P)).K;
         pragma
           Loop_Invariant
             (for all I in 1 .. P =>
                T.Branches (I) = M.Data (Boundary (M.Size, I)).K);
      end loop;
      for P in 1 .. Pages (L) loop
         T.Root (P) := T.Branches (Boundary (L, P));
         pragma
           Loop_Invariant
             (for all I in 1 .. P =>
                T.Root (I) = T.Branches (Boundary (L, I)));
      end loop;
   end Pack;

   --  Fence keys are inclusive maxima. Beyond the greatest key, descend
   --  through the rightmost child to obtain the one-past-the-end cut.
   function Child (Keys : Fences; K : Key; Before, Last : Count) return Count
   with
     Pre  =>
       Keys'First = 1
       and then Before < Last
       and then Last <= Keys'Last
       and then (Before = 0 or else Keys (Before) < K),
     Post =>
       Child'Result in Before + 1 .. Last
       and then (Child'Result = 1 or else Keys (Child'Result - 1) < K)
       and then (Child'Result = Last or else Keys (Child'Result) >= K)
   is
   begin
      for I in Before + 1 .. Last - 1 loop
         if Keys (I) >= K then
            return I;
         end if;
         pragma Loop_Invariant (Keys (I) < K);
      end loop;
      return Last;
   end Child;

   function Lower_Bound (T : Tree; K : Key) return Count is
      N                         : constant Count := T.Leaves.Size;
      L                         : constant Count := Pages (N);
      B                         : constant Count := Pages (L);
      Branch, Leaf, First, Last : Count;
   begin
      if L <= 1 then
         return Search (T.Leaves, K, 0, N);
      end if;
      Branch := Child (T.Root, K, 0, B);
      Occupancy (L, Branch);
      First := Boundary (L, Branch - 1);
      Last := Boundary (L, Branch);
      pragma Assert (First = 0 or else T.Branches (First) < K);
      pragma Assert (Last = L or else T.Branches (Last) >= K);
      Leaf := Child (T.Branches, K, First, Last);
      Occupancy (N, Leaf);
      First := Boundary (N, Leaf - 1);
      Last := Boundary (N, Leaf);
      pragma Assert (First = 0 or else T.Leaves.Data (First).K < K);
      pragma Assert (Last = N or else T.Leaves.Data (Last).K >= K);
      return Search (T.Leaves, K, First, (if Last = N then N else Last - 1));
   end Lower_Bound;

   procedure Find
     (T : Tree; K : Key; Found : out Boolean; V : out Value; N : out Count) is
   begin
      N := Lower_Bound (T, K);
      Found := At_Key (T.Leaves, K, N);
      V := (if Found then T.Leaves.Data (N + 1).V else 0);
   end Find;
end B_Plus_Trees;
