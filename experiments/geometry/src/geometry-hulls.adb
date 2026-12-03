package body Geometry.Hulls
  with SPARK_Mode
is
   function T (O, P : Point; S : Chain_Side) return Big.Valid_Big_Integer
   is (Value (Position (P, S)) - Value (Position (O, S)))
   with Ghost;
   function Area (O, P, Q : Point) return Big.Valid_Big_Integer
   is (Value (Twice_Area (O, P, Q)))
   with Ghost;

   procedure Pivot (O, B, C, Q : Point; S : Chain_Side)
   with
     Ghost,
     Post =>
       T (O, B, S) * Area (O, C, Q)
       = T (O, C, S) * Area (O, B, Q) - T (O, Q, S) * Area (O, B, C)
   is
      procedure Expand (A, U, V : Point)
      with
        Post =>
          Area (A, U, V)
          = (Value (Wide (U.X)) - Value (Wide (A.X)))
            * (Value (Wide (V.Y)) - Value (Wide (A.Y)))
            - (Value (Wide (U.Y)) - Value (Wide (A.Y)))
              * (Value (Wide (V.X)) - Value (Wide (A.X)))
      is
      begin
         null;
      end Expand;
   begin
      Expand (O, C, Q);
      Expand (O, B, Q);
      Expand (O, B, C);
   end Pivot;

   procedure Transitive (O, B, C, Q : Point; S : Chain_Side)
   with
     Ghost,
     Pre  =>
       Position (O, S) < Position (B, S)
       and then Position (O, S) < Position (C, S)
       and then Position (O, S) < Position (Q, S)
       and then Supports (O, C, B, S)
       and then Supports (O, B, Q, S),
     Post => Supports (O, C, Q, S)
   is
   begin
      Pivot (O, B, C, Q, S);
      pragma Assert (Area (O, C, B) = -Area (O, B, C));
      pragma Assert (T (O, C, S) * Area (O, B, Q) >= 0);
      pragma Assert (T (O, Q, S) * Area (O, C, B) >= 0);
      pragma Assert (Area (O, C, Q) >= 0);
      if Area (O, C, Q) = 0 then
         pragma Assert (Area (O, B, Q) = 0 and Area (O, C, B) = 0);
      end if;
   end Transitive;

   procedure Behind (A, O, C, Q : Point; S : Chain_Side)
   with
     Ghost,
     Pre  =>
       Position (A, S) < Position (O, S)
       and then Position (O, S) < Position (C, S)
       and then Position (Q, S) <= Position (O, S)
       and then Supports (A, O, C, S)
       and then Supports (A, O, Q, S),
     Post => Supports (O, C, Q, S)
   is
   begin
      Pivot (O, A, C, Q, S);
      pragma Assert (Area (O, A, Q) = -Area (A, O, Q));
      pragma Assert (Area (O, A, C) = -Area (A, O, C));
      pragma Assert (T (O, C, S) * Area (O, A, Q) <= 0);
      pragma Assert (T (O, Q, S) * Area (O, A, C) >= 0);
      pragma Assert (Area (O, C, Q) >= 0);
   end Behind;

   --  Compare eligible successors by slope, breaking collinear ties at the
   --  farthest projection. Every eligible point is strictly ahead of O.
   function Next
     (P : Point_Array; O : Point; S : Chain_Side; Seed : Positive)
      return Positive
   with
     Pre  => Seed in P'Range and then Position (O, S) < Position (P (Seed), S),
     Post =>
       Next'Result in P'Range
       and then Position (O, S) < Position (P (Next'Result), S)
       and then (for all Q of P =>
                   (if Position (O, S) < Position (Q, S)
                    then Supports (O, P (Next'Result), Q, S)))
   is
      Best : Positive := Seed;
      procedure Replace (Old, New_Id : Positive; Last : Natural)
      with
        Ghost,
        Pre  =>
          Old in P'Range
          and then New_Id in P'Range
          and then Last <= P'Last
          and then Position (O, S) < Position (P (Old), S)
          and then Position (O, S) < Position (P (New_Id), S)
          and then Supports (O, P (New_Id), P (Old), S)
          and then (for all J in P'First .. Last =>
                      (if Position (O, S) < Position (P (J), S)
                       then Supports (O, P (Old), P (J), S))),
        Post =>
          (for all J in P'First .. Last =>
             (if Position (O, S) < Position (P (J), S)
              then Supports (O, P (New_Id), P (J), S)))
      is
      begin
         for J in P'First .. Last loop
            if Position (O, S) < Position (P (J), S) then
               Transitive (O, P (Old), P (New_Id), P (J), S);
            end if;
            pragma
              Loop_Invariant
                (for all K in P'First .. J =>
                   (if Position (O, S) < Position (P (K), S)
                    then Supports (O, P (New_Id), P (K), S)));
         end loop;
      end Replace;
   begin
      for I in P'Range loop
         pragma
           Loop_Invariant
             (Best in P'Range
                and then Position (O, S) < Position (P (Best), S));
         pragma
           Loop_Invariant
             (for all J in P'First .. I - 1 =>
                (if Position (O, S) < Position (P (J), S)
                 then Supports (O, P (Best), P (J), S)));
         if Position (O, S) < Position (P (I), S)
           and then not Supports (O, P (Best), P (I), S)
         then
            pragma
              Assert (Area (O, P (I), P (Best)) = -Area (O, P (Best), P (I)));
            Replace (Best, I, I - 1);
            Best := I;
         end if;
      end loop;
      return Best;
   end Next;

   function Reference_Next
     (P : Point_Array; O : Point; S : Chain_Side; Seed : Positive)
      return Positive
   with
     Pre  => Seed in P'Range and then Position (O, S) < Position (P (Seed), S),
     Post =>
       Reference_Next'Result in P'Range
       and then Position (O, S) < Position (P (Reference_Next'Result), S)
       and then (for all Q of P =>
                   (if Position (O, S) < Position (Q, S)
                    then Supports (O, P (Reference_Next'Result), Q, S)))
   is
      Witness : constant Positive := Next (P, O, S, Seed)
      with Ghost;
   begin
      for I in P'Range loop
         if Position (O, S) < Position (P (I), S)
           and then (for all Q of P =>
                       (if Position (O, S) < Position (Q, S)
                        then Supports (O, P (I), Q, S)))
         then
            return I;
         end if;
         pragma Loop_Invariant (Witness > I);
      end loop;
      raise Program_Error;
   end Reference_Next;

   procedure Complete_Support
     (P : Point_Array; A, O, C : Point; S : Chain_Side; First : Boolean)
   with
     Ghost,
     Pre  =>
       Position (O, S) < Position (C, S)
       and then (if First
                 then (for all Q of P => Position (O, S) <= Position (Q, S))
                 else
                   Position (A, S) < Position (O, S)
                   and then Supports (A, O, C, S)
                   and then (for all Q of P => Supports (A, O, Q, S)))
       and then (for all Q of P =>
                   (if Position (O, S) < Position (Q, S)
                    then Supports (O, C, Q, S))),
     Post => (for all Q of P => Supports (O, C, Q, S))
   is
   begin
      for I in P'Range loop
         if Position (P (I), S) <= Position (O, S) then
            if First then
               pragma Assert (P (I) = O);
               pragma Assert (Twice_Area (O, C, P (I)) = 0);
            else
               Behind (A, O, C, P (I), S);
            end if;
         end if;
         pragma
           Loop_Invariant
             (for all J in P'First .. I => Supports (O, C, P (J), S));
      end loop;
   end Complete_Support;

   --  A decreasing amount of output space is available at each step. Count
   --  points below the current projection in the proof only, so the march
   --  needs neither sorted input nor a runtime permutation.
   function Rank
     (P : Point_Array; X : Wide; S : Chain_Side; N : Natural) return Natural
   with
     Ghost,
     Pre                => N <= P'Length,
     Subprogram_Variant => (Decreases => N),
     Post               =>
       Rank'Result <= N
       and then Rank'Result
                = (if N = 0
                   then 0
                   else
                     Rank (P, X, S, N - 1)
                     + Boolean'Pos (Position (P (P'First + (N - 1)), S) <= X))
   is
   begin
      if N = 0 then
         return 0;
      end if;
      return
        Rank (P, X, S, N - 1)
        + Boolean'Pos (Position (P (P'First + (N - 1)), S) <= X);
   end Rank;

   procedure Advance (P : Point_Array; X : Wide; J : Positive; S : Chain_Side)
   with
     Ghost,
     Pre  => J in P'Range and then X < Position (P (J), S),
     Post =>
       Rank (P, X, S, P'Length) < Rank (P, Position (P (J), S), S, P'Length)
   is
      Y : constant Wide := Position (P (J), S);
   begin
      for I in P'Range loop
         pragma
           Loop_Invariant
             (Rank (P, X, S, I - P'First) <= Rank (P, Y, S, I - P'First));
         pragma
           Loop_Invariant
             (if I > J
                then
                  Rank (P, X, S, I - P'First) < Rank (P, Y, S, I - P'First));
         pragma
           Assert
             (Rank (P, X, S, I - P'First + 1)
                <= Rank (P, Y, S, I - P'First + 1));
         pragma
           Assert
             (if I >= J
                then
                  Rank (P, X, S, I - P'First + 1)
                  < Rank (P, Y, S, I - P'First + 1));
      end loop;
   end Advance;

   function Build
     (P : Point_Array; S : Chain_Side; Exhaustive : Boolean) return Point_Array
   with Post => Is_Envelope (P, Build'Result, S)
   is
      H           : Point_Array (1 .. P'Length) := [others => (0, 0)];
      N           : Natural;
      First, Last : Positive;
   begin
      if P'Length = 0 then
         return H;
      end if;
      First := P'First;
      Last := P'First;
      for I in P'Range loop
         if Position (P (I), S) < Position (P (First), S) then
            First := I;
         end if;
         if Position (P (I), S) > Position (P (Last), S) then
            Last := I;
         end if;
         pragma Loop_Invariant (First in P'Range and then Last in P'Range);
         pragma
           Loop_Invariant
             (for all J in P'First .. I =>
                Position (P (First), S) <= Position (P (J), S)
                and Position (P (J), S) <= Position (P (Last), S));
      end loop;
      H (1) := P (First);
      N := 1;
      Advance (P, -1, First, S);
      while Position (H (N), S) < Position (P (Last), S) loop
         pragma
           Loop_Invariant
             (N in 1 .. P'Length
                and then N <= Rank (P, Position (H (N), S), S, P'Length));
         pragma Loop_Invariant (H (1) = P (First));
         pragma
           Loop_Invariant
             (for all J in 1 .. N => (for some Q of P => Q = H (J)));
         pragma
           Loop_Invariant
             (for all J in 1 .. N - 1 =>
                Position (H (J), S) < Position (H (J + 1), S)
                and then (for all Q of P =>
                            Supports (H (J), H (J + 1), Q, S)));
         pragma Loop_Variant (Increases => Position (H (N), S));
         declare
            J     : constant Positive :=
              (if Exhaustive
               then Reference_Next (P, H (N), S, Last)
               else Next (P, H (N), S, Last));
            Prior : constant Point := H (if N = 1 then 1 else N - 1)
            with Ghost;
         begin
            Complete_Support (P, Prior, H (N), P (J), S, N = 1);
            Advance (P, Position (H (N), S), J, S);
            N := N + 1;
            H (N) := P (J);
         end;
      end loop;
      pragma
        Assert
          (for all Q of P =>
             Position (H (1), S) <= Position (Q, S)
             and Position (Q, S) <= Position (H (N), S));
      pragma Assert (for all J in 1 .. N => (for some Q of P => Q = H (J)));
      pragma Assert (Is_Envelope (P, H (1 .. N), S));
      return H (1 .. N);
   end Build;
   function Envelope (P : Point_Array; Side : Chain_Side) return Point_Array
   is (Build (P, Side, False));
   function Reference_Envelope
     (P : Point_Array; Side : Chain_Side) return Point_Array
   is (Build (P, Side, True));
   function Convex_Hull (P : Point_Array) return Boundary is
      L : constant Point_Array := Envelope (P, Lower);
      U : constant Point_Array := Envelope (P, Upper);
   begin
      return (L'Length, U'Length, L, U);
   end Convex_Hull;
end Geometry.Hulls;
