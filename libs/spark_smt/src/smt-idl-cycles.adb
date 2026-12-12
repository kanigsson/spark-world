package body SMT.IDL.Cycles
  with SPARK_Mode
is
   type Marks is array (Positive range <>) of Natural;
   function Count (Seen : Marks; K : Natural) return Natural
   with
     Ghost,
     Pre                => Seen'First = 1 and then K <= Seen'Last,
     Post               =>
       Count'Result <= K
       and then (if (for all I in 1 .. K => Seen (I) = 0)
                 then Count'Result = 0),
     Subprogram_Variant => (Decreases => K);
   function Count (Seen : Marks; K : Natural) return Natural
   is (if K = 0 then 0 else Count (Seen, K - 1) + Boolean'Pos (Seen (K) > 0));

   procedure Visit (Seen : in out Marks; V, I : Positive)
   with
     Pre  =>
       Seen'First = 1
       and then V in Seen'Range
       and then Seen (V) = 0
       and then Seen'Last <= Max_Nodes,
     Post =>
       Count (Seen, Seen'Last) = Count (Seen'Old, Seen'Last) + 1
       and then (for all J in Seen'Range =>
                   Seen (J) = (if J = V then I else Seen'Old (J)))
   is
      Old : constant Marks := Seen
      with Ghost;
   begin
      Seen (V) := I;
      for J in Seen'Range loop
         pragma
           Loop_Invariant
             (Count (Seen, J) = Count (Old, J) + Boolean'Pos (J >= V));
      end loop;
   end Visit;

   --  If the sum of bounds along this predecessor cycle were zero,
   --  every edge would be tight and the change times would strictly
   --  decrease all the way back to the starting vertex.
   procedure Negative
     (A : Atom_Array; F, M : SAT.Assignment; S : State; P : Path)
   with
     Ghost,
     Pre  =>
       S'Last >= 1
       and then Invariant (A, F, M, S, S'Last)
       and then Walk (A, M, P)
       and then (for all I of P => S (Select_Edge (A (I), M (I)).X).Via = I)
       and then Select_Edge (A (P (1)), M (P (1))).X
                = Select_Edge (A (P (P'Last)), M (P (P'Last))).Y,
     Post => Negative_Cycle (A, F, M, P)
   is
      Root : constant Positive := Select_Edge (A (P (1)), M (P (1))).X;
   begin
      for K in P'Range loop
         pragma
           Assert (Linked (A, F, M, S, Select_Edge (A (P (K)), M (P (K))).X));
         pragma Loop_Invariant (for all J in 1 .. K => F (P (J)));
         pragma
           Loop_Invariant
             (declare
                  V : constant Positive :=
                    Select_Edge (A (P (K)), M (P (K))).Y;
                  D : constant Long_Long_Integer := S (Root).Cost - S (V).Cost;
                begin
                  D >= Sum (A, M, P, K)
                  and then (if D = Sum (A, M, P, K)
                            then S (Root).Changed > S (V).Changed));
      end loop;
   end Negative;

   procedure Extract
     (A     : Atom_Array;
      F, M  : SAT.Assignment;
      S     : State;
      Last  : Positive;
      Edges : out Path;
      Used  : out Positive)
   is
      Seen  : Marks (S'Range) := [others => 0];
      Trail : Path (S'Range) := [others => 1];
      V     : Positive := Last;
      K     : Natural := 0;
   begin
      while Seen (V) = 0 loop
         pragma Loop_Invariant (V in S'Range);
         pragma Loop_Invariant (K = Count (Seen, Seen'Last));
         pragma
           Loop_Invariant (K <= S'Last and then S (V).Changed >= S'Last - K);
         pragma Loop_Invariant (for all J in 1 .. K => Trail (J) in A'Range);
         pragma
           Loop_Invariant
             (for all J in 1 .. K =>
                S (Select_Edge (A (Trail (J)), M (Trail (J))).X).Via
                = Trail (J));
         pragma
           Loop_Invariant
             (for all J in 2 .. K =>
                Select_Edge (A (Trail (J - 1)), M (Trail (J - 1))).Y
                = Select_Edge (A (Trail (J)), M (Trail (J))).X);
         pragma
           Loop_Invariant
             (if K > 0 then Select_Edge (A (Trail (K)), M (Trail (K))).Y = V);
         pragma
           Loop_Invariant
             (for all U in Seen'Range =>
                (if Seen (U) > 0
                 then
                   Seen (U) <= K
                   and then Select_Edge
                              (A (Trail (Seen (U))), M (Trail (Seen (U))))
                              .X
                            = U));
         pragma Loop_Variant (Increases => K);
         Visit (Seen, V, K + 1);
         pragma Assert (K < S'Last);
         pragma Assert (Linked (A, F, M, S, V));
         K := K + 1;
         Trail (K) := S (V).Via;
         V := Select_Edge (A (Trail (K)), M (Trail (K))).Y;
      end loop;
      Used := K - Seen (V) + 1;
      Edges := [others => 1];
      Edges (1 .. Used) := Trail (Seen (V) .. K);
      pragma
        Assert
          (for all J in 1 .. Used => Edges (J) = Trail (Seen (V) + J - 1));
      Negative (A, F, M, S, Edges (1 .. Used));
   end Extract;
end SMT.IDL.Cycles;
