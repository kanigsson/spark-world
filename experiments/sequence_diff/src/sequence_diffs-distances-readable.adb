with Ada.Unchecked_Deallocation;

package body Sequence_Diffs.Distances.Readable
  with SPARK_Mode
is
   function Strict (L : Matches) return Boolean
   is (for all K in L'Range =>
         (for all C in L'First .. K - 1 =>
            L (C).X < L (K).X and then L (C).Y < L (K).Y))
   with Ghost;

   procedure Order_Facts (A, B : Sequence; X, Y, I, J : Count; L : Matches)
   with Ghost, Pre => Common (A, B, L, X, Y, I, J), Post => Strict (L)
   is
   begin
      for K in L'Range loop
         for J in reverse L'First .. K - 1 loop
            pragma
              Loop_Invariant
                (for all C in J .. K - 1 =>
                   L (C).X < L (K).X and then L (C).Y < L (K).Y);
         end loop;
         pragma
           Loop_Invariant
             (for all U in L'First .. K =>
                (for all C in L'First .. U - 1 =>
                   L (C).X < L (U).X and then L (C).Y < L (U).Y));
      end loop;
   end Order_Facts;
   function Matching_Ends
     (A, B : Sequence; X, Y, I, J : Count; Prefix, Suffix : Natural)
      return Boolean
   is (Region (A, B, X, Y, I, J)
       and then Prefix <= Natural'Min (I - X, J - Y)
       and then Suffix <= Natural'Min (I - X, J - Y) - Prefix
       and then (for all U in X + 1 .. X + Prefix => A (U) = B (Y + (U - X)))
       and then (for all U in I - Suffix + 1 .. I => A (U) = B (J - (I - U))))
   with Ghost;

   function Edge_Pairs
     (A, B : Sequence; X, Y, I, J : Count; Prefix, Suffix : Natural)
      return Matches
   with
     Pre  => Matching_Ends (A, B, X, Y, I, J, Prefix, Suffix),
     Post =>
       Edge_Pairs'Result'First = 1
       and then Edge_Pairs'Result'Last = Prefix + Suffix
       and then Common (A, B, Edge_Pairs'Result, X, Y, I, J)
       and then Strict (Edge_Pairs'Result)
       and then (for all K in 1 .. Prefix =>
                   Edge_Pairs'Result (K) = (X + K, Y + K))
       and then (for all K in 1 .. Suffix =>
                   Edge_Pairs'Result (Prefix + Suffix - K + 1)
                   = (I - K + 1, J - K + 1))
   is
      Length : constant Natural := Prefix + Suffix;
      function At_Rank (K : Positive) return Matched_Pair
      with
        Pre  =>
          Matching_Ends (A, B, X, Y, I, J, Prefix, Suffix)
          and then Length = Prefix + Suffix
          and then K <= Length,
        Post =>
          (if K <= Prefix
           then At_Rank'Result = (X + K, Y + K)
           else At_Rank'Result = (I - (Length - K), J - (Length - K)))
          and then At_Rank'Result.X in X + 1 .. I
          and then At_Rank'Result.Y in Y + 1 .. J
          and then A (At_Rank'Result.X) = B (At_Rank'Result.Y)
      is
      begin
         if K <= Prefix then
            return (X + K, Y + K);
         end if;
         return (I - (Length - K), J - (Length - K));
      end At_Rank;
   begin
      return
         L : constant Matches (1 .. Length) :=
           [for K in 1 .. Length => At_Rank (K)]
      do
         for K in L'Range loop
            pragma Assert (L (K) = At_Rank (K));
            pragma Assert (A (L (K).X) = B (L (K).Y));
            pragma Loop_Invariant (Common (A, B, L (1 .. K), X, Y, I, J));
         end loop;
         Order_Facts (A, B, X, Y, I, J, L);
      end return;
   end Edge_Pairs;

   type Ends is record
      Prefix, Suffix : Count;
   end record;

   function Trim (A, B : Sequence; X, Y, I, J : Count) return Ends
   with
     Pre  => Region (A, B, X, Y, I, J),
     Post =>
       Trim'Result.Prefix <= Natural'Min (I - X, J - Y)
       and then Trim'Result.Suffix
                <= Natural'Min (I - X, J - Y) - Trim'Result.Prefix
       and then (for all U in X + 1 .. X + Trim'Result.Prefix =>
                   A (U) = B (Y + (U - X)))
       and then (for all U in I - Trim'Result.Suffix + 1 .. I =>
                   A (U) = B (J - (I - U)))
       and then (if Trim'Result.Prefix < Natural'Min (I - X, J - Y)
                 then
                   A (X + Trim'Result.Prefix + 1)
                   /= B (Y + Trim'Result.Prefix + 1))
       and then (if Trim'Result.Suffix + Trim'Result.Prefix
                   < Natural'Min (I - X, J - Y)
                 then A (I - Trim'Result.Suffix) /= B (J - Trim'Result.Suffix))
   is
      Prefix, Suffix : Count := 0;
      Limit          : constant Natural := Natural'Min (I - X, J - Y);
   begin
      while Prefix < Limit and then A (X + Prefix + 1) = B (Y + Prefix + 1)
      loop
         pragma Loop_Variant (Decreases => Limit - Prefix);
         pragma
           Loop_Invariant
             (Prefix <= Limit
                and then (for all U in X + 1 .. X + Prefix =>
                            A (U) = B (Y + (U - X))));
         Prefix := Prefix + 1;
      end loop;
      while Suffix < Limit - Prefix and then A (I - Suffix) = B (J - Suffix)
      loop
         pragma Loop_Variant (Decreases => Limit - Suffix);
         pragma
           Loop_Invariant
             (Suffix <= Limit - Prefix
                and then (for all U in I - Suffix + 1 .. I =>
                            A (U) = B (J - (I - U))));
         Suffix := Suffix + 1;
      end loop;
      return (Prefix, Suffix);
   end Trim;

   function Shift_Plan
     (A, B : Sequence; X, Y, I, J : Count; Text : Sequence; Relative : Matches)
      return Matches
   with
     Pre  =>
       Region (A, B, X, Y, I, J)
       and then Text'First = 1
       and then Text'Last = (I - X) + (J - Y)
       and then Text = A (X + 1 .. I) & B (Y + 1 .. J)
       and then Relative'First = 1
       and then Relative'Last = Relative'Length
       and then Relative'Length <= Natural'Min (I - X, J - Y)
       and then Anchors.Chain (Text, I - X, Relative),
     Post =>
       Shift_Plan'Result'First = 1
       and then Shift_Plan'Result'Last = Relative'Last
       and then Common (A, B, Shift_Plan'Result, X, Y, I, J)
       and then Strict (Shift_Plan'Result)
       and then (for all K in Relative'Range =>
                   Shift_Plan'Result (K)
                   = (X + Relative (K).X, Y + Relative (K).Y))
   is
   begin
      return
         L : constant Matches (Relative'Range) :=
           [for K in Relative'Range =>
              (X + Relative (K).X, Y + Relative (K).Y)]
      do
         for K in L'Range loop
            pragma
              Assert
                (A (L (K).X) = Text (Relative (K).X)
                   and then B (L (K).Y) = Text ((I - X) + Relative (K).Y));
            pragma Loop_Invariant (Common (A, B, L (1 .. K), X, Y, I, J));
         end loop;
         Order_Facts (A, B, X, Y, I, J, L);
      end return;
   end Shift_Plan;

   function Choose
     (A, B : Sequence; X, Y, I, J : Count; Method : Style) return Matches
   with
     Pre  => Region (A, B, X, Y, I, J),
     Post =>
       Choose'Result'First = 1
       and then Choose'Result'Last = Choose'Result'Length
       and then Choose'Result'Length <= Natural'Min (I - X, J - Y)
       and then Common (A, B, Choose'Result, X, Y, I, J)
       and then Strict (Choose'Result)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Common);
      Edges : constant Ends := Trim (A, B, X, Y, I, J);
   begin
      if I = X or else J = Y or else Edges.Prefix + Edges.Suffix > 0 then
         return Edge_Pairs (A, B, X, Y, I, J, Edges.Prefix, Edges.Suffix);
      end if;
      declare
         N : constant Count := I - X;
         type Sequence_Ref is access Sequence;
         procedure Free is new
           Ada.Unchecked_Deallocation (Sequence, Sequence_Ref);
         T : Sequence_Ref :=
           new Sequence'(1 .. N + (J - Y) => Default_Element);
      begin
         T (1 .. N) := A (X + 1 .. I);
         T (N + 1 .. T'Last) := B (Y + 1 .. J);
         return
            Result : constant Matches :=
              Shift_Plan
                (A, B, X, Y, I, J, T.all, Anchors.Plan (T.all, N, Method))
         do
            Free (T);
         end return;
      end;
   end Choose;

   function Prev_X (List : Matches; K : Positive; X : Count) return Natural
   is (if K = List'First then X else List (K - 1).X)
   with
     Pre => List'Last < Integer'Last and then K in List'First .. List'Last + 1;
   function Prev_Y (List : Matches; K : Positive; Y : Count) return Natural
   is (if K = List'First then Y else List (K - 1).Y)
   with
     Pre => List'Last < Integer'Last and then K in List'First .. List'Last + 1;

   procedure Fallback (A, B : Sequence; X, Y, I, J : Count; Map : out Pairing)
   with
     Pre  =>
       Region (A, B, X, Y, I, J)
       and then Map'First = X + 1
       and then Map'Last = I,
     Post =>
       Ordered (A, B, X, Y, I, J, Map)
       and then 2
                * Kept (Map)
                + Optimum
                    (A (X + 1 .. I),
                     B (Y + 1 .. J),
                     I - X,
                     J - Y,
                     Insert_Delete)
                = (I - X) + (J - Y)
   is
      type Matches_Ref is access Matches;
      procedure Free is new Ada.Unchecked_Deallocation (Matches, Matches_Ref);
      L       : Matches_Ref :=
        new Matches'(1 .. Natural'Min (I - X, J - Y) => (1, 1));
      Last, K : Natural;
   begin
      Shortest.Optimal_Matches
        (A (X + 1 .. I), B (Y + 1 .. J), 64, L.all, Last);
      Map := [others => 0];
      K := 0;
      for U in Map'Range loop
         pragma
           Loop_Invariant
             (K <= Last and then (if K < Last then X + L (K + 1).X >= U));
         pragma Loop_Invariant (if K > 0 then X + L (K).X < U);
         pragma Loop_Invariant (Kept (Map (X + 1 .. U - 1)) = K);
         pragma
           Loop_Invariant
             (Ordered (A, B, X, Y, U - 1, J, Map (X + 1 .. U - 1)));
         pragma
           Loop_Invariant
             (for all Z in X + 1 .. U - 1 =>
                Map (Z) = 0 or else (K > 0 and then Map (Z) <= Y + L (K).Y));
         if K < Last and then X + L (K + 1).X = U then
            K := K + 1;
            Map (U) := Y + L (K).Y;
         end if;
         pragma Assert (if K < Last then X + L (K + 1).X > U);
         pragma Assert (if U = I then K = Last);
         pragma Assert (Kept (Map (X + 1 .. U)) = K);
      end loop;
      pragma Assert (K = Last and then Kept (Map) = K);
      Free (L);
   end Fallback;

   function Best_Map (A, B : Sequence; X, Y, I, J : Count) return Pairing
   with
     Pre  => Region (A, B, X, Y, I, J),
     Post =>
       Ordered (A, B, X, Y, I, J, Best_Map'Result)
       and then 2
                * Kept (Best_Map'Result)
                + Optimum
                    (A (X + 1 .. I),
                     B (Y + 1 .. J),
                     I - X,
                     J - Y,
                     Insert_Delete)
                = (I - X) + (J - Y)
   is
   begin
      return M : Pairing (X + 1 .. I) do
         Fallback (A, B, X, Y, I, J, M);
      end return;
   end Best_Map;

   --  An anchor partitions the source into its preceding gap and its own
   --  matched position. The sentinel after the final anchor owns the tail.
   function Interval (L : Matches; U : Positive) return Positive
   with
     Ghost,
     Pre  => L'First = 1 and then L'Last in 0 .. Max_Length,
     Post =>
       Interval'Result in 1 .. L'Last + 1
       and then (if Interval'Result <= L'Last then L (Interval'Result).X >= U)
       and then (for all K in 1 .. Interval'Result - 1 => L (K).X < U)
   is
   begin
      for K in L'Range loop
         if L (K).X >= U then
            return K;
         end if;
         pragma Loop_Invariant (for all H in 1 .. K => L (H).X < U);
      end loop;
      return L'Last + 1;
   end Interval;

   function Resolve
     (A, B       : Sequence;
      X, Y, I, J : Count;
      Method     : Style;
      U          : Positive;
      L          : Matches;
      K          : Positive) return Natural
   is (if L'Length = 0
       then Best_Map (A, B, X, Y, I, J) (U)
       elsif K > L'Last
       then Target (A, B, L (L'Last).X, L (L'Last).Y, I, J, Method, U)
       elsif L (K).X = U
       then L (K).Y
       else
         Target
           (A,
            B,
            Prev_X (L, K, X),
            Prev_Y (L, K, Y),
            L (K).X - 1,
            L (K).Y - 1,
            Method,
            U))
   with
     Ghost,
     Pre                =>
       Region (A, B, X, Y, I, J)
       and then U in X + 1 .. I
       and then L'First = 1
       and then L'Last in 0 .. Max_Length
       and then Common (A, B, L, X, Y, I, J)
       and then K = Interval (L, U),
     Subprogram_Variant => (Decreases => I - X, Decreases => 0);
   function Target
     (A, B : Sequence; X, Y, I, J : Count; Method : Style; U : Positive)
      return Natural
   is (Resolve
         (A,
          B,
          X,
          Y,
          I,
          J,
          Method,
          U,
          Choose (A, B, X, Y, I, J, Method),
          Interval (Choose (A, B, X, Y, I, J, Method), U)));

   procedure Link_Gap
     (A, B       : Sequence;
      X, Y, I, J : Count;
      Method     : Style;
      K          : Positive;
      Map        : Pairing)
   with
     Ghost,
     Pre  =>
       Region (A, B, X, Y, I, J)
       and then (declare
                   L : constant Matches := Choose (A, B, X, Y, I, J, Method);
                 begin
                   L'Length > 0
                   and then K in 1 .. L'Last + 1
                   and then Map'First = Prev_X (L, K, X) + 1
                   and then Map'Last = (if K <= L'Last then L (K).X - 1 else I)
                   and then Conforms
                              (A,
                               B,
                               Map'First - 1,
                               Prev_Y (L, K, Y),
                               Map'Last,
                               (if K <= L'Last then L (K).Y - 1 else J),
                               Method,
                               Map)),
     Post =>
       (for all U in Map'Range =>
          Map (U) = Target (A, B, X, Y, I, J, Method, U))
   is
      L : constant Matches := Choose (A, B, X, Y, I, J, Method);
   begin
      for U in Map'Range loop
         pragma Assert (Interval (L, U) = K);
         pragma Assert (Map (U) = Target (A, B, X, Y, I, J, Method, U));
         pragma
           Loop_Invariant
             (for all H in Map'First .. U =>
                Map (H) = Target (A, B, X, Y, I, J, Method, H));
      end loop;
   end Link_Gap;

   procedure Join_Ordered
     (A, B : Sequence; X, Y, U, V, I, J : Count; Map : Pairing)
   with
     Ghost,
     Pre  =>
       Region (A, B, X, Y, I, J)
       and then U in X .. I
       and then V in Y .. J
       and then Map'First = X + 1
       and then Map'Last = I
       and then Ordered (A, B, X, Y, U, V, Map (X + 1 .. U))
       and then Ordered (A, B, U, V, I, J, Map (U + 1 .. I)),
     Post => Ordered (A, B, X, Y, I, J, Map)
   is
   begin
      for K in U + 1 .. I loop
         pragma Loop_Invariant (Ordered (A, B, X, Y, K, J, Map (X + 1 .. K)));
      end loop;
   end Join_Ordered;

   procedure Solve
     (A, B : Sequence; X, Y, I, J : Count; Method : Style; Map : out Pairing)
   with
     Pre                =>
       Region (A, B, X, Y, I, J)
       and then Map'First = X + 1
       and then Map'Last = I,
     Post               =>
       Ordered (A, B, X, Y, I, J, Map)
       and then Conforms (A, B, X, Y, I, J, Method, Map),
     Subprogram_Variant => (Decreases => I - X)
   is
      L : constant Matches := Choose (A, B, X, Y, I, J, Method);
      U : Count := X;
      V : Count := Y;
   begin
      if L'Length = 0 then
         Map := Best_Map (A, B, X, Y, I, J);
         for U in Map'Range loop
            pragma
              Assert
                (Target (A, B, X, Y, I, J, Method, U)
                   = Best_Map (A, B, X, Y, I, J) (U));
            pragma
              Loop_Invariant
                (for all H in Map'First .. U =>
                   Map (H) = Target (A, B, X, Y, I, J, Method, H));
         end loop;
         return;
      end if;
      Map := [others => 0];
      for K in L'Range loop
         pragma
           Loop_Invariant (U = Prev_X (L, K, X) and then V = Prev_Y (L, K, Y));
         pragma Loop_Invariant (Ordered (A, B, X, Y, U, V, Map (X + 1 .. U)));
         pragma
           Loop_Invariant
             (for all C in X + 1 .. U =>
                Map (C) = Target (A, B, X, Y, I, J, Method, C));
         Solve
           (A,
            B,
            U,
            V,
            L (K).X - 1,
            L (K).Y - 1,
            Method,
            Map (U + 1 .. L (K).X - 1));
         Link_Gap (A, B, X, Y, I, J, Method, K, Map (U + 1 .. L (K).X - 1));
         U := L (K).X;
         V := L (K).Y;
         Map (U) := V;
         pragma Assert (Interval (L, U) = K);
         pragma Assert (V = Target (A, B, X, Y, I, J, Method, U));
      end loop;
      Solve (A, B, U, V, I, J, Method, Map (U + 1 .. I));
      Join_Ordered (A, B, X, Y, U, V, I, J, Map);
      Link_Gap (A, B, X, Y, I, J, Method, L'Last + 1, Map (U + 1 .. I));
   end Solve;

   procedure Match (A, B : Sequence; Method : Style; Map : out Pairing) is
   begin
      Solve (A, B, 0, 0, A'Length, B'Length, Method, Map);
   end Match;

   function Chosen_Matches (A, B : Sequence; Method : Style) return Matches is
      type Map_Ref is access Pairing;
      type Matches_Ref is access Matches;
      procedure Free is new Ada.Unchecked_Deallocation (Pairing, Map_Ref);
      procedure Free is new Ada.Unchecked_Deallocation (Matches, Matches_Ref);
      Map   : Map_Ref := new Pairing'(1 .. A'Length => 0);
      L     : Matches_Ref := new Matches'(1 .. A'Length => (1, 1));
      Used  : Natural := 0;
      Index : Pairing (A'Range) := [others => 0]
      with Ghost;
   begin
      Match (A, B, Method, Map.all);
      for K in Map'Range loop
         pragma Loop_Invariant (Used < K and then Used <= B'Length);
         pragma
           Loop_Invariant
             (Common (A, B, L (1 .. Used), 0, 0, K - 1, B'Length));
         pragma
           Loop_Invariant
             (if Used > 0
                then
                  L (Used).Y = Map (L (Used).X) and then L (Used).Y >= Used);
         pragma
           Loop_Invariant (for all C in 1 .. Used => Map (L (C).X) = L (C).Y);
         pragma
           Loop_Invariant
             (for all U in 1 .. K - 1 =>
                (if Map (U) > 0
                 then Index (U) in 1 .. Used and then L (Index (U)).X = U));
         if Map (K) > 0 then
            Used := Used + 1;
            L (Used) := (K, Map (K));
            Index (K) := Used;
         end if;
      end loop;
      Free (Map);
      return Result : constant Matches := L (1 .. Used) do
         Free (L);
      end return;
   end Chosen_Matches;

   procedure Diff
     (A, B : Sequence; Method : Style; S : out Script; Last : out Natural)
   is
      L : constant Matches := Chosen_Matches (A, B, Method);
   begin
      From_Matches (A, B, L, S, Last);
   end Diff;
end Sequence_Diffs.Distances.Readable;
