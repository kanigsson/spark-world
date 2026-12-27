with Ada.Unchecked_Deallocation;

package body Diff_Increasing
  with SPARK_Mode
is
   procedure Lemma_Longest
     (Values, Pile, Alternative : Numbers; Last : Natural) is
   begin
      for I in Alternative'Range loop
         pragma Assert (Pile (Alternative (I)) <= Last);
         if I > Alternative'First then
            pragma
              Assert (Values (Alternative (I - 1)) < Values (Alternative (I)));
         end if;
         pragma
           Loop_Invariant
             (Pile (Alternative (I)) >= I - Alternative'First + 1);
      end loop;
   end Lemma_Longest;

   function Ordered (Values, Tails : Numbers; N, Seen : Natural) return Boolean
   is (N <= Tails'Length
       and then Seen <= Values'Length
       and then (for all K in 1 .. N =>
                   Tails (K) in 1 .. Seen
                   and then (for all J in 1 .. K - 1 =>
                               Tails (J) in 1 .. Seen
                               and then Values (Tails (J))
                                        < Values (Tails (K)))))
   with Pre => Values'First = 1 and then Tails'First = 1;

   function First_At_Least
     (Values, Tails : Numbers; N, Seen, V : Natural) return Positive
   with
     Pre  =>
       Values'First = 1
       and then Tails'First = 1
       and then N < Integer'Last
       and then Ordered (Values, Tails, N, Seen),
     Post =>
       First_At_Least'Result in 1 .. N + 1
       and then (for all K in 1 .. First_At_Least'Result - 1 =>
                   Values (Tails (K)) < V)
       and then (for all K in First_At_Least'Result .. N =>
                   Values (Tails (K)) >= V)
   is
      L : Positive := 1;
      R : Positive := N + 1;
      M : Positive;
   begin
      while L < R loop
         pragma Loop_Variant (Decreases => R - L);
         pragma Loop_Invariant (L <= R and then R <= N + 1);
         pragma
           Loop_Invariant (for all K in 1 .. L - 1 => Values (Tails (K)) < V);
         pragma
           Loop_Invariant (for all K in R .. N => Values (Tails (K)) >= V);
         M := L + (R - L) / 2;
         if Values (Tails (M)) < V then
            L := M + 1;
         else
            R := M;
         end if;
      end loop;
      return L;
   end First_At_Least;

   procedure Prepend
     (Values : Numbers; Chosen : in out Numbers; Node, K, N : Positive)
   with
     Pre  =>
       K in Chosen'Range
       and then N in K .. Chosen'Last
       and then N < Integer'Last
       and then Node in Values'Range
       and then Increasing (Values, Chosen (K + 1 .. N))
       and then (if K < N
                 then
                   Node < Chosen (K + 1)
                   and then Values (Node) < Values (Chosen (K + 1))),
     Post => Chosen (K) = Node and then Increasing (Values, Chosen (K .. N))
   is
   begin
      Chosen (K) := Node;
   end Prepend;

   procedure Longest
     (Values : Numbers; Chosen, Pile : out Numbers; Last : out Natural)
   is
      type Ref is access Numbers;
      procedure Free is new Ada.Unchecked_Deallocation (Numbers, Ref);
      Tails, Previous : Ref := new Numbers'(Values'Range => 0);
      N               : Natural := 0;
      Node            : Natural;
      R               : Positive;
   begin
      Pile := [others => 0];
      Chosen := [others => 0];
      for I in Values'Range loop
         pragma
           Loop_Invariant
             (N < I and then Ordered (Values, Tails.all, N, I - 1));
         pragma Loop_Invariant (for all K in 1 .. N => Pile (Tails (K)) = K);
         pragma
           Loop_Invariant (Covers (Values (1 .. I - 1), Pile (1 .. I - 1), N));
         pragma
           Loop_Invariant
             (for all J in 1 .. I - 1 =>
                Values (Tails (Pile (J))) <= Values (J)
                and then (if Pile (J) > 1
                          then
                            Previous (J) in 1 .. J - 1
                            and then Pile (Previous (J)) = Pile (J) - 1
                            and then Values (Previous (J)) < Values (J)));
         R := First_At_Least (Values, Tails.all, N, I - 1, Values (I));
         pragma
           Assert
             (for all J in 1 .. I - 1 =>
                (if Values (J) < Values (I) then Pile (J) < R));
         if R > 1 then
            Previous (I) := Tails (R - 1);
         end if;
         Pile (I) := R;
         Tails (R) := I;
         N := Natural'Max (N, R);
      end loop;
      Last := N;
      if N > 0 then
         Node := Tails (N);
         for K in reverse 1 .. N loop
            pragma
              Loop_Invariant (Node in Values'Range and then Pile (Node) = K);
            pragma Loop_Invariant (Increasing (Values, Chosen (K + 1 .. N)));
            pragma
              Loop_Invariant
                (if K < N
                   then
                     Node < Chosen (K + 1)
                     and then Values (Node) < Values (Chosen (K + 1)));
            Prepend (Values, Chosen, Node, K, N);
            Node := Previous (Node);
         end loop;
      end if;
      Free (Tails);
      Free (Previous);
   end Longest;
end Diff_Increasing;
