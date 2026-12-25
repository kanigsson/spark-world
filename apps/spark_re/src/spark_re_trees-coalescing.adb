package body Spark_Re_Trees.Coalescing
  with SPARK_Mode
is
   function Compatible (Nodes : Tree; A, B : Node) return Boolean
   is (A.Kind = Repeat_Node
       and then B.Kind = Repeat_Node
       and then A.Low + B.Low <= Max_Repetition
       and then (A.Unlimited
                 or else B.Unlimited
                 or else A.High + B.High <= Max_Repetition)
       and then Get (Nodes, A.Left).Kind = Bytes_Node
       and then Get (Nodes, B.Left).Kind = Bytes_Node
       and then Alphabet (Nodes, Get (Nodes, A.Left))
                = Alphabet (Nodes, Get (Nodes, B.Left)))
   with
     Pre =>
       (Static =>
          Tree_Valid (Nodes)
          and then Node_Valid (A, Max_Nodes)
          and then Node_Valid (B, Max_Nodes));

   function Together (Base, A, B : Node) return Node
   is (Base
       with delta
         Kind      => Repeat_Node,
         Left      => A.Left,
         Low       => A.Low + B.Low,
         High      =>
           (if A.Unlimited or else B.Unlimited then 0 else A.High + B.High),
         Unlimited => A.Unlimited or B.Unlimited)
   with
     Pre =>
       (Static =>
          A.Low + B.Low <= Max_Repetition
          and then (A.Unlimited
                    or else B.Unlimited
                    or else A.High + B.High <= Max_Repetition));

   function Target (Nodes : Tree; I : Live_Node) return Live_Node
   is (if Get (Nodes, I).Kind = Concat_Node
         and then Get (Nodes, Get (Nodes, I).Right).Kind
                  in Bytes_Node | End_Node | Start_Node | Empty_Node
       then Target (Nodes, Get (Nodes, I).Left)
       else I)
   with
     Ghost              => Static,
     Pre                => Tree_Valid (Nodes),
     Subprogram_Variant => (Decreases => I),
     Post               => Target'Result <= I;

   --  In (X A) B reuse the inner concatenation for the combined run.
   --  In A B the outer concatenation is the run. In both cases the
   --  original operands are intact and can be used for the proof.
   function Parent (Nodes : Tree; I : Live_Node) return Live_Node
   is (if Get (Nodes, Get (Nodes, I).Left).Kind = Concat_Node
       then Get (Nodes, I).Left
       else I)
   with
     Ghost => Static,
     Pre   => Tree_Valid (Nodes) and then Get (Nodes, I).Kind = Concat_Node;

   function First (Nodes : Tree; I : Live_Node) return Live_Node
   is (if Parent (Nodes, I) = I
       then Get (Nodes, I).Left
       else Get (Nodes, Parent (Nodes, I)).Right)
   with
     Ghost => Static,
     Pre   => Tree_Valid (Nodes) and then Get (Nodes, I).Kind = Concat_Node;

   function Fits (Nodes : Tree; I : Live_Node) return Boolean
   is (Get (Nodes, I).Kind = Concat_Node
       and then (declare
                   Base : constant Node := Get (Nodes, Parent (Nodes, I));
                 begin
                   Base.Low = 0
                   and then Base.High = 0
                   and then not Base.Unlimited
                   and then Compatible
                              (Nodes,
                               Get (Nodes, First (Nodes, I)),
                               Get (Nodes, Get (Nodes, I).Right))))
   with Ghost => Static, Pre => Tree_Valid (Nodes);

   function Replacement (Nodes : Tree; I, J : Live_Node) return Node
   is (declare
         K    : constant Live_Node := Parent (Nodes, I);
         Base : constant Node := Get (Nodes, K);
         N    : constant Node := Get (Nodes, I);
       begin
         (if J = K
          then
            Together
              (Base, Get (Nodes, First (Nodes, I)), Get (Nodes, N.Right))
          elsif J = I
          then (N with delta Left => Base.Left, Right => K)
          else Get (Nodes, J)))
   with Ghost => Static, Pre => Tree_Valid (Nodes) and then Fits (Nodes, I);

   function Restored (N : Node; L : Node_Id) return Node
   is (N
       with delta
         Kind      => Concat_Node,
         Low       => 0,
         High      => 0,
         Unlimited => False,
         Left      => L)
   with Ghost => Static;

   function Original (Nodes : Tree; How : Change) return Tree
   is (declare
         P : constant Node_Id := How.Parent;
         K : constant Node_Id := How.Left;
       begin
         (if P not in Nodes.Data'Range
          then Nodes
          elsif Get (Nodes, P).Kind = Repeat_Node
          then
            (Nodes
             with delta
               Data =>
                 (Nodes.Data with delta P => Restored (Get (Nodes, P), K)))
          elsif K in 1 .. P - 1
          then
            (Nodes
             with delta
               Data =>
                 (Nodes.Data
                  with delta
                    K => Restored (Get (Nodes, K), Get (Nodes, P).Left),
                    P =>
                      (Get (Nodes, P)
                       with delta Left => K, Right => How.Right)))
          else Nodes));

   function Applied (A, B : Tree; I : Live_Node) return Boolean
   is (Tree_Valid (A)
       and then Tree_Valid (B)
       and then Fits (A, I)
       and then Same_Classes (A, B)
       and then (for all J in Live_Node => Get (B, J) = Replacement (A, I, J)))
   with Ghost => Static;

   function Valid (Nodes : Tree; Root : Live_Node; How : Change) return Boolean
   is (How.Parent = 0
       or else (declare
                  A : constant Tree := Original (Nodes, How);
                begin
                  Applied (A, Nodes, How.Parent)
                  and then Target (A, Root) = How.Parent));

   procedure Lemma_Target (A, B : Tree; Root : Live_Node)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (A) and then Tree_Valid (B) and then Same (A, B),
     Post               => Target (A, Root) = Target (B, Root),
     Subprogram_Variant => (Decreases => Root)
   is
      N : constant Node := Get (A, Root);
   begin
      if N.Kind = Concat_Node then
         pragma Assert (Get (A, N.Right) = Get (B, N.Right));
         Lemma_Target (A, B, N.Left);
      end if;
   end Lemma_Target;

   --  The two optimizations are composed via the nodes they can read.
   --  No equality of unused slots beyond the bounds is needed.
   procedure Lemma_Transport (A, B, C, D : Tree; Root, I : Live_Node)
   with
     Ghost => Static,
     Pre   =>
       Applied (A, C, I)
       and then Target (A, Root) = I
       and then Same (A, B)
       and then Same (C, D),
     Post  => Applied (B, D, I) and then Target (B, Root) = I
   is
      K : constant Live_Node := Parent (A, I);
      X : constant Live_Node := First (A, I);
      Y : constant Live_Node := Get (A, I).Right;
   begin
      pragma Assert (Tree_Valid (B) and then Tree_Valid (D));
      pragma Assert (Same_Classes (B, D));
      Lemma_Target (A, B, Root);
      pragma Assert (Get (A, I) = Get (B, I));
      pragma Assert (Get (A, Get (A, I).Left) = Get (B, Get (A, I).Left));
      pragma Assert (Parent (B, I) = K and then First (B, I) = X);
      pragma Assert (Get (A, X) = Get (B, X) and then Get (A, Y) = Get (B, Y));
      pragma Assert (Same_Node (A, B, Get (A, X).Left));
      pragma Assert (Same_Node (A, B, Get (A, Y).Left));
      pragma Assert (Fits (B, I));
      pragma Assert (Replacement (A, I, K) = Replacement (B, I, K));
      pragma Assert (Replacement (A, I, I) = Replacement (B, I, I));
      pragma
        Assert
          (for all J in Live_Node =>
             Replacement (A, I, J) = Replacement (B, I, J));
   end Lemma_Transport;

   procedure Lemma_Change_Frame (A, B : Tree; Root : Live_Node; How : Change)
   is
      U : constant Tree := Original (A, How);
      V : constant Tree := Original (B, How);
   begin
      pragma Assert (Same (U, V));
      if How.Parent /= 0 then
         Lemma_Transport (U, V, A, B, Root, How.Parent);
      end if;
   end Lemma_Change_Frame;

   --  Looking down the left spine stops at the last nontrivial term.
   --  A suffix of leaves cannot refer back to a modified node.
   procedure Combine (Nodes : in out Tree; Root : Live_Node; How : out Change)
   is
      I   : Live_Node := Root;
      Old : constant Tree := Nodes
      with Ghost => Static;
   begin
      How := (others => <>);
      loop
         pragma Loop_Variant (Decreases => I);
         pragma
           Loop_Invariant (Static => Target (Nodes, Root) = Target (Nodes, I));
         if Get (Nodes, I).Kind /= Concat_Node then
            return;
         end if;
         exit when
           Get (Nodes, Get (Nodes, I).Right).Kind
           not in Bytes_Node | End_Node | Start_Node | Empty_Node;
         I := Get (Nodes, I).Left;
      end loop;
      if Get (Nodes, Get (Nodes, I).Right).Kind /= Repeat_Node then
         return;
      end if;
      declare
         N    : constant Node := Get (Nodes, I);
         L    : constant Node := Get (Nodes, N.Left);
         B    : constant Node := Get (Nodes, N.Right);
         Head : constant Boolean := L.Kind = Concat_Node;
         K    : constant Live_Node := (if Head then N.Left else I);
         Base : constant Node := Get (Nodes, K);
         A    : constant Node := (if Head then Get (Nodes, L.Right) else L);
      begin
         if Base.Low = 0
           and then Base.High = 0
           and then not Base.Unlimited
           and then Compatible (Nodes, A, B)
         then
            pragma Assert (Static => Fits (Nodes, I));
            pragma Assert (Static => K = Parent (Nodes, I));
            pragma Assert (Static => Target (Nodes, Root) = I);
            How := (I, N.Left, N.Right);
            Nodes.Data (K) := Together (Base, A, B);
            if Head then
               Nodes.Data (I).Left := L.Left;
               Nodes.Data (I).Right := K;
            end if;
            pragma Assert (Static => Get (Nodes, K) = Replacement (Old, I, K));
            pragma Assert (Static => Get (Nodes, I) = Replacement (Old, I, I));
            pragma
              Assert
                (Static =>
                   (for all J in Live_Node =>
                      Get (Nodes, J) = Replacement (Old, I, J)));
            pragma Assert (Static => Node_Valid (Get (Nodes, K), K - 1));
            pragma Assert (Static => Node_Valid (Get (Nodes, I), I - 1));
            pragma Assert (Static => Tree_Valid (Nodes));
            pragma Assert (Static => Applied (Old, Nodes, I));
            pragma Assert (Static => Get (Original (Nodes, How), K) = Base);
            pragma Assert (Static => Get (Original (Nodes, How), I) = N);
            pragma Assert (Static => Same (Old, Original (Nodes, How)));
            Lemma_Transport
              (Old, Original (Nodes, How), Nodes, Nodes, Root, I);
            Lemma_Byte_Nodes (Nodes, Old, Root, Root);
         end if;
      end;
   end Combine;

   function Within (N : Node; Size : Natural) return Boolean
   is (Size >= N.Low and then (N.Unlimited or else Size <= N.High))
   with Ghost => Static;

   function Uniform
     (Set : Byte_Set; Text : String; F, L : Natural) return Boolean
   is (for all J in F .. L - 1 => Set (Text (Text'First + J)))
   with Ghost => Static, Pre => F <= L and then L <= Text'Length;

   --  A copy consumes one byte. The only possible witness for a
   --  nonempty first iteration is F + 1, including at an infinite tail.
   procedure Lemma_Bytes
     (T               : Tree;
      J               : Live_Node;
      Text            : String;
      F, L, Low, High : Natural;
      Unlimited       : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (T)
       and then Get (T, J).Kind = Repeat_Node
       and then Get (T, Get (T, J).Left).Kind = Bytes_Node
       and then F <= L
       and then L <= Text'Length
       and then Low <= Max_Repetition
       and then High <= Max_Repetition
       and then (Unlimited or else Low <= High),
     Post               =>
       Repeated_Matches (T, J, Text, F, L, Low, High, Unlimited)
       = (L - F >= Low
          and then (Unlimited or else L - F <= High)
          and then Uniform
                     (Alphabet (T, Get (T, Get (T, J).Left)), Text, F, L)),
     Subprogram_Variant => (Decreases => L - F)
   is
      Id  : constant Live_Node := Get (T, J).Left;
      Set : constant Byte_Set := Alphabet (T, Get (T, Id));
   begin
      if F = L then
         pragma Assert (not Matches (T, Id, Text, F, F));
      elsif Unlimited or else High /= 0 then
         declare
            Lo : constant Natural := (if Low = 0 then 0 else Low - 1);
            Hi : constant Natural := (if Unlimited then High else High - 1);
         begin
            Lemma_Bytes (T, J, Text, F + 1, L, Lo, Hi, Unlimited);
            pragma
              Assert
                (for all M in F .. L =>
                   (if Matches (T, Id, Text, F, M) then M = F + 1));
            pragma
              Assert
                (Matches (T, Id, Text, F, F + 1)
                   = Set (Text (Text'First + F)));
            pragma
              Assert
                (Repeated_Matches (T, J, Text, F, L, Low, High, Unlimited)
                   = (Matches (T, Id, Text, F, F + 1)
                      and then Repeated_Matches
                                 (T, J, Text, F + 1, L, Lo, Hi, Unlimited)));
            pragma
              Assert
                (Uniform (Set, Text, F, L)
                   = (Set (Text (Text'First + F))
                      and then Uniform (Set, Text, F + 1, L)));
         end;
      end if;
   end Lemma_Bytes;

   --  State the result over the common byte set. This lets the
   --  caller reason about the split without transporting class
   --  equality through each quantified Uniform predicate.
   procedure Lemma_Unit
     (T : Tree; J : Live_Node; Text : String; F, L : Natural; Set : Byte_Set)
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (T)
       and then Get (T, J).Kind = Repeat_Node
       and then Get (T, Get (T, J).Left).Kind = Bytes_Node
       and then Set = Alphabet (T, Get (T, Get (T, J).Left))
       and then F <= L
       and then L <= Text'Length,
     Post  =>
       Matches (T, J, Text, F, L)
       = (Within (Get (T, J), L - F) and then Uniform (Set, Text, F, L))
   is
      N : constant Node := Get (T, J);
   begin
      Lemma_Bytes (T, J, Text, F, L, N.Low, N.High, N.Unlimited);
   end Lemma_Unit;

   --  Assign as many copies as possible to the first run while
   --  leaving the second its minimum. This supplies a witness for
   --  the reverse implication, irrespective of lazy suffixes.
   function Boundary (A, B, C : Node; F, L : Natural) return Natural
   with
     Ghost => Static,
     Pre   =>
       F <= L
       and then Within (C, L - F)
       and then C.Low = A.Low + B.Low
       and then C.Unlimited = (A.Unlimited or B.Unlimited)
       and then (if not C.Unlimited then C.High = A.High + B.High)
       and then (A.Unlimited or A.Low <= A.High)
       and then (B.Unlimited or B.Low <= B.High),
     Post  =>
       Boundary'Result in F .. L
       and then Within (A, Boundary'Result - F)
       and then Within (B, L - Boundary'Result)
   is
      N : constant Natural := (L - F) - B.Low;
   begin
      return F + (if A.Unlimited then N else Natural'Min (A.High, N));
   end Boundary;

   function Pair
     (T : Tree; X, Y : Live_Node; Text : String; F, L : Natural) return Boolean
   is (for some M in F .. L =>
         Matches (T, X, Text, F, M) and then Matches (T, Y, Text, M, L))
   with
     Ghost => Static,
     Pre   => Tree_Valid (T) and then F <= L and then L <= Text'Length;

   procedure Lemma_Pair
     (A, B : Tree; I : Live_Node; Text : String; F, L : Natural)
   with
     Ghost => Static,
     Pre   => Applied (A, B, I) and then F <= L and then L <= Text'Length,
     Post  =>
       Matches (B, Parent (A, I), Text, F, L)
       = Pair (A, First (A, I), Get (A, I).Right, Text, F, L)
   is
      --  Lemma_Unit gives both directions. We need no unfolding of
      --  the general tree semantics while considering split points.
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Matches);
      K   : constant Live_Node := Parent (A, I);
      X   : constant Live_Node := First (A, I);
      Y   : constant Live_Node := Get (A, I).Right;
      P   : constant Node := Get (A, X);
      Q   : constant Node := Get (A, Y);
      R   : constant Node := Get (B, K);
      Set : constant Byte_Set := Alphabet (A, Get (A, P.Left));
   begin
      pragma Assert (R = Together (Get (A, K), P, Q));
      pragma Assert (Get (B, P.Left) = Get (A, P.Left));
      pragma Assert (Set = Alphabet (A, Get (A, Q.Left)));
      pragma Assert (Set = Alphabet (B, Get (B, R.Left)));
      Lemma_Unit (B, K, Text, F, L, Set);
      if Matches (B, K, Text, F, L) then
         declare
            M : constant Natural := Boundary (P, Q, R, F, L);
         begin
            Lemma_Unit (A, X, Text, F, M, Set);
            Lemma_Unit (A, Y, Text, M, L, Set);
            pragma
              Assert
                (Uniform (Set, Text, F, M) and then Uniform (Set, Text, M, L));
            pragma
              Assert
                (Matches (A, X, Text, F, M)
                   and then Matches (A, Y, Text, M, L));
         end;
      else
         for M in F .. L loop
            Lemma_Unit (A, X, Text, F, M, Set);
            Lemma_Unit (A, Y, Text, M, L, Set);
            pragma
              Assert
                (if Within (P, M - F) and then Within (Q, L - M)
                   then Within (R, L - F));
            pragma
              Assert
                (if Uniform (Set, Text, F, M)
                     and then Uniform (Set, Text, M, L)
                   then Uniform (Set, Text, F, L));
            pragma
              Assert
                (not (Matches (A, X, Text, F, M)
                      and then Matches (A, Y, Text, M, L)));
            pragma
              Loop_Invariant
                (for all J in F .. M =>
                   not (Matches (A, X, Text, F, J)
                        and then Matches (A, Y, Text, J, L)));
         end loop;
      end if;
   end Lemma_Pair;

   function Same_Language
     (A, B : Tree; I : Live_Node; Text : String) return Boolean
   is (for all F in 0 .. Text'Length =>
         (for all L in F .. Text'Length =>
            Matches (A, I, Text, F, L) = Matches (B, I, Text, F, L)))
   with Ghost => Static, Pre => Tree_Valid (A) and then Tree_Valid (B);

   --  A preceding term can itself contain a repetition. Lift equality
   --  of its body over all spans to equality for each remaining count.
   procedure Lemma_Repetition_Frame
     (A, B            : Tree;
      I               : Live_Node;
      Text            : String;
      F, L, Low, High : Natural;
      Unlimited       : Boolean)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (A)
       and then Tree_Valid (B)
       and then Get (A, I).Kind = Repeat_Node
       and then Get (B, I) = Get (A, I)
       and then Same_Language (A, B, Get (A, I).Left, Text)
       and then F <= L
       and then L <= Text'Length
       and then Low <= Max_Repetition
       and then High <= Max_Repetition
       and then (Unlimited or else Low <= High),
     Post               =>
       Repeated_Matches (A, I, Text, F, L, Low, High, Unlimited)
       = Repeated_Matches (B, I, Text, F, L, Low, High, Unlimited),
     Subprogram_Variant =>
       (Decreases => Low, Decreases => High, Decreases => L - F)
   is
   begin
      if Low > 0 or else (F < L and then (Unlimited or else High > 0)) then
         declare
            Start : constant Natural :=
              (if Low = 0 and Unlimited then F + 1 else F);
            Lo    : constant Natural := (if Low = 0 then 0 else Low - 1);
            Hi    : constant Natural := (if Unlimited then High else High - 1);
         begin
            for M in Start .. L loop
               Lemma_Repetition_Frame (A, B, I, Text, M, L, Lo, Hi, Unlimited);
               pragma
                 Loop_Invariant
                   (for all J in Start .. M =>
                      Repeated_Matches (A, I, Text, J, L, Lo, Hi, Unlimited)
                      = Repeated_Matches
                          (B, I, Text, J, L, Lo, Hi, Unlimited));
            end loop;
         end;
      end if;
   end Lemma_Repetition_Frame;

   procedure Lemma_Frame (A, B : Tree; I : Live_Node; Text : String)
   with
     Ghost              => Static,
     Pre                =>
       Tree_Valid (A)
       and then Tree_Valid (B)
       and then Same_Classes (A, B)
       and then (for all J in 1 .. I => Get (A, J) = Get (B, J)),
     Post               => Same_Language (A, B, I, Text),
     Subprogram_Variant => (Decreases => I)
   is
      N : constant Node := Get (A, I);
   begin
      if N.Kind in Concat_Node | Alt_Node | Repeat_Node then
         Lemma_Frame (A, B, N.Left, Text);
         if N.Kind /= Repeat_Node then
            Lemma_Frame (A, B, N.Right, Text);
         end if;
      end if;
      for F in 0 .. Text'Length loop
         for L in F .. Text'Length loop
            if N.Kind = Repeat_Node then
               Lemma_Repetition_Frame
                 (A, B, I, Text, F, L, N.Low, N.High, N.Unlimited);
            end if;
            pragma
              Assert (Matches (A, I, Text, F, L) = Matches (B, I, Text, F, L));
            pragma
              Loop_Invariant
                (for all J in F .. L =>
                   Matches (A, I, Text, F, J) = Matches (B, I, Text, F, J));
         end loop;
         pragma
           Loop_Invariant
             (for all S in 0 .. F =>
                (for all J in S .. Text'Length =>
                   Matches (A, I, Text, S, J) = Matches (B, I, Text, S, J)));
      end loop;
   end Lemma_Frame;

   function Cut
     (A : Tree; X, Y : Live_Node; Text : String; F, L : Natural) return Natural
   with
     Ghost => Static,
     Pre   =>
       Tree_Valid (A)
       and then F <= L
       and then L <= Text'Length
       and then Pair (A, X, Y, Text, F, L),
     Post  =>
       Cut'Result in F .. L
       and then Matches (A, X, Text, F, Cut'Result)
       and then Matches (A, Y, Text, Cut'Result, L)
   is
   begin
      for M in F .. L loop
         if Matches (A, X, Text, F, M) and then Matches (A, Y, Text, M, L) then
            return M;
         end if;
         pragma
           Loop_Invariant
             (for all J in F .. M =>
                not (Matches (A, X, Text, F, J)
                     and then Matches (A, Y, Text, J, L)));
      end loop;
      pragma Assert (False);
      return F;
   end Cut;

   --  Keep the split between the prefix and the two runs. Introduce
   --  or remove only the split between the runs.
   procedure Lemma_Combine
     (A, B : Tree; I : Live_Node; Text : String; F, L : Natural)
   with
     Ghost => Static,
     Pre   => Applied (A, B, I) and then F <= L and then L <= Text'Length,
     Post  => Matches (A, I, Text, F, L) = Matches (B, I, Text, F, L)
   is
      K : constant Live_Node := Parent (A, I);
      N : constant Node := Get (A, I);
      Y : constant Live_Node := N.Right;
   begin
      if K = I then
         Lemma_Pair (A, B, I, Text, F, L);
         pragma
           Assert
             (Matches (A, I, Text, F, L) = Pair (A, N.Left, Y, Text, F, L));
      else
         declare
            P    : constant Live_Node := Get (A, K).Left;
            X    : constant Live_Node := First (A, I);
            U, V : Natural;
         begin
            pragma Assert (K = N.Left and then Get (A, K).Kind = Concat_Node);
            pragma Assert (Get (B, I) = (N with delta Left => P, Right => K));
            pragma Assert (for all J in 1 .. P => Get (A, J) = Get (B, J));
            Lemma_Frame (A, B, P, Text);
            if Matches (A, I, Text, F, L) then
               V := Cut (A, K, Y, Text, F, L);
               U := Cut (A, P, X, Text, F, V);
               Lemma_Pair (A, B, I, Text, U, L);
               pragma Assert (Pair (A, X, Y, Text, U, L));
               pragma
                 Assert
                   (Matches (B, P, Text, F, U)
                      and then Matches (B, K, Text, U, L));
               pragma Assert (Matches (B, I, Text, F, L));
            elsif Matches (B, I, Text, F, L) then
               U := Cut (B, P, K, Text, F, L);
               Lemma_Pair (A, B, I, Text, U, L);
               V := Cut (A, X, Y, Text, U, L);
               pragma
                 Assert
                   (Matches (A, P, Text, F, U)
                      and then Matches (A, X, Text, U, V));
               pragma Assert (Matches (A, K, Text, F, V));
               pragma Assert (Matches (A, I, Text, F, L));
            end if;
         end;
      end if;
   end Lemma_Combine;

   procedure Lemma_Span
     (A, B : Tree; I, Root : Live_Node; Text : String; F, L : Natural)
   with
     Ghost              => Static,
     Pre                =>
       Applied (A, B, I)
       and then Target (A, Root) = I
       and then F <= L
       and then L <= Text'Length,
     Post               =>
       Matches (A, Root, Text, F, L) = Matches (B, Root, Text, F, L),
     Subprogram_Variant => (Decreases => Root)
   is
      N : constant Node := Get (A, Root);
   begin
      if I = Root then
         Lemma_Combine (A, B, I, Text, F, L);
      else
         pragma Assert (N.Kind = Concat_Node and then I < Root);
         pragma Assert (Get (B, Root) = N);
         pragma
           Assert
             (Get (A, N.Right).Kind
              in Bytes_Node | Start_Node | End_Node | Empty_Node);
         pragma Assert (Get (B, N.Right) = Get (A, N.Right));
         for M in F .. L loop
            Lemma_Span (A, B, I, N.Left, Text, F, M);
            pragma
              Assert
                (Matches (A, N.Right, Text, M, L)
                   = Matches (B, N.Right, Text, M, L));
            pragma
              Loop_Invariant
                (for all J in F .. M =>
                   Matches (A, N.Left, Text, F, J)
                   = Matches (B, N.Left, Text, F, J)
                   and Matches (A, N.Right, Text, J, L)
                       = Matches (B, N.Right, Text, J, L));
         end loop;
      end if;
   end Lemma_Span;

   procedure Lemma_Equivalent
     (Nodes : Tree;
      Root  : Live_Node;
      How   : Change;
      Text  : String;
      Whole : Boolean)
   is
      A : constant Tree := Original (Nodes, How);
   begin
      if How.Parent = 0 then
         pragma
           Assert
             (Tree_Accepts (A, Root, Text, Whole)
                = Tree_Accepts (Nodes, Root, Text, Whole));
      elsif Whole then
         Lemma_Span (A, Nodes, How.Parent, Root, Text, 0, Text'Length);
      else
         for F in 0 .. Text'Length loop
            for L in F .. Text'Length loop
               Lemma_Span (A, Nodes, How.Parent, Root, Text, F, L);
               pragma
                 Loop_Invariant
                   (for all J in F .. L =>
                      Matches (A, Root, Text, F, J)
                      = Matches (Nodes, Root, Text, F, J));
            end loop;
            pragma
              Loop_Invariant
                (for all S in 0 .. F =>
                   (for all J in S .. Text'Length =>
                      Matches (A, Root, Text, S, J)
                      = Matches (Nodes, Root, Text, S, J)));
         end loop;
      end if;
   end Lemma_Equivalent;
end Spark_Re_Trees.Coalescing;
