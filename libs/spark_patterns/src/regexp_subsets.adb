package body Regexp_Subsets
  with SPARK_Mode
is
   procedure Transitions
     (Code : Symbols;
      V    : Images;
      I    : State_Id;
      Next : out Frontier;
      Stop : out Boolean)
   is
      X : constant Frontier := [for B in 0 .. V.Upper => V.Rows (I, B)];
   begin
      pragma Assert (Static => Same (X, View (V.Rows, I)));

      declare
         E : constant Effect := Project (Code, X, 0);
      begin
         Stop := Final (E, X (0) (0));
         Next := [0 => Eligible (E, X (0) (0)), others => Zero];
      end;
      for B in 1 .. V.Upper loop
         Next (B) := Eligible (Project (Code, X, B), X (0) (0));
         pragma
           Loop_Invariant
             (Static =>
                (for all J in 0 .. B =>
                   Identical
                     (Next (J), Eligible (Project (Code, X, J), X (0) (0)))));
      end loop;
   end Transitions;

   procedure Filter (X : Frontier; A : Alphabet; K : Index; Y : out Frontier)
   is
   begin
      Y := [for B in Y'Range => X (B) and A.Value (K, B)];
   end Filter;

   function Explore
     (Code : Symbols; A : Alphabet; Limit : State_Id) return Images
   with
     Pre  =>
       Bounded (Code)
       and then A.Upper = Code'Length / Width
       and then Limit > 0,
     Post => (Static => Initialized (Explore'Result, Code))
   is
      Next, X     : Frontier (0 .. A.Upper);
      Unused_Stop : Boolean;
      I           : Positive := 1;
   begin
      return
         V : Images (A.Upper, Limit) :=
           (A.Upper, Limit, 1, [others => [others => Zero]])
      do
         V.Rows (1, 0) := Initial_Mask;
         while I <= V.Last loop
            pragma Loop_Invariant (I <= V.Last and V.Last <= Limit);
            pragma Loop_Invariant (Static => Initialized (V, Code));
            pragma Loop_Variant (Increases => I);
            Transitions (Code, V, I, Next, Unused_Stop);
            for K in 0 .. A.Last loop
               pragma Loop_Invariant (V.Last in 1 .. Limit);
               pragma Loop_Invariant (Static => Initialized (V, Code));
               Filter (Next, A, K, X);
               if Lookup (V.Rows, V.Last, X) > V.Last then
                  if V.Last = Limit then
                     V.Last := 0;
                     return;
                  end if;
                  V.Last := V.Last + 1;
                  Put (V.Rows, V.Last, X);
               end if;
            end loop;
            I := I + 1;
         end loop;
      end return;
   end Explore;

   function Discover (Code : Symbols; A : Alphabet) return Images is
      --  Reserve a few extra rows for expressions such as a leading
      --  wildcard. When more subsets are reachable, grow geometrically
      --  and release each temporary bank before the next attempt.
      Limit : State_Id :=
        Integer'Min (State_Id'Last, Integer'Max (32, Code'Length + 16));
   begin
      loop
         pragma Loop_Invariant (Limit > 0);
         pragma Loop_Variant (Increases => Limit);
         declare
            V : constant Images := Explore (Code, A, Limit);
         begin
            if V.Last /= 0 or else Limit = State_Id'Last then
               return V;
            end if;
         end;
         Limit := State_Id'Min (State_Id'Last, 4 * Limit);
      end loop;
   end Discover;
end Regexp_Subsets;
