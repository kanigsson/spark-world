with BWT_Induced.Suffixes.Fast.Prefixes;
with BWT_Induced.Suffixes.Fast.Order;
with BWT_Induced.Suffixes.Fast.Pairs;

private package BWT_Induced.Suffixes.Fast.Codes
  with SPARK_Mode, Ghost
is
   use type Order.Relation;
   type Code is range 0 .. (BWT.Max_Length + 1)**2;
   type Sequence is array (Positive range <>) of Code;

   function Valid (Rank : Slots) return Boolean
   is (Rank'First = 1
       and then Rank'Last in 1 .. BWT.Max_Length / 2
       and then (for all V of Rank => V in Rank'Range));
   function Join (R, K : Natural) return Code
   is (Code (R) * (BWT.Max_Length + 1) + Code (K))
   with Pre => R <= BWT.Max_Length and then K <= BWT.Max_Length;

   function Value (Rank : Slots; P, Span : Positive) return Code
   is (Join (Rank (P), Prefixes.Second (Rank, P, Span)))
   with Pre => Valid (Rank) and then P in Rank'Range;

   function Order_Of (A, B : Code) return Order.Relation
   is (if A < B
       then Order.Less
       elsif A > B
       then Order.Greater
       else Order.Equal);

   procedure Compare_Keys (Rank : Slots; A, B, Span : Positive)
   with
     Pre  => Valid (Rank) and then A in Rank'Range and then B in Rank'Range,
     Post =>
       Order_Of (Value (Rank, A, Span), Value (Rank, B, Span))
       = (if Rank (A) /= Rank (B)
          then Prefixes.Numeric_Order (Rank (A), Rank (B))
          else
            Prefixes.Numeric_Order
              (Prefixes.Second (Rank, A, Span),
               Prefixes.Second (Rank, B, Span)));

   function Keys (A, Rank : Slots; Span : Positive) return Sequence
   is ([for I in A'Range => Value (Rank, A (I), Span)])
   with
     Pre =>
       Valid (Rank)
       and then A'First = 1
       and then A'Last = Rank'Last
       and then (for all P of A => P in Rank'Range);

   function Ascending (S : Sequence) return Boolean
   is (for all I in S'Range => (for all J in I .. S'Last => S (I) <= S (J)));

   function Starts (S : Sequence; I : Positive) return Boolean
   is (I = S'First or else S (I) /= S (I - 1))
   with Pre => I in S'Range;

   function Run_End (S : Sequence; I : Positive) return Positive
   is (if I = S'Last or else S (I) /= S (I + 1) then I else Run_End (S, I + 1))
   with
     Pre                => S'Last < BWT.Max_Length and then I in S'Range,
     Post               => Run_End'Result in I .. S'Last,
     Subprogram_Variant => (Decreases => S'Last - I);

   procedure Run_Order (S : Sequence; I, J : Positive)
   with
     Pre                =>
       Ascending (S)
       and then S'Last < BWT.Max_Length
       and then I in S'Range
       and then J in I .. S'Last,
     Post               =>
       Run_End (S, I) <= Run_End (S, J)
       and then ((Run_End (S, I) = Run_End (S, J)) = (S (I) = S (J)))
       and then ((J <= Run_End (S, I)) = (S (I) = S (J))),
     Subprogram_Variant => (Decreases => J - I);

   procedure Relate (S : Sequence; I, J : Positive)
   with
     Pre  =>
       Ascending (S)
       and then S'Last < BWT.Max_Length
       and then I in S'Range
       and then J in S'Range,
     Post =>
       Prefixes.Numeric_Order (Run_End (S, I), Run_End (S, J))
       = Order_Of (S (I), S (J))
       and then (if I <= J
                 then
                   Run_End (S, I) <= Run_End (S, J)
                   and then ((Run_End (S, I) = Run_End (S, J))
                             = (J <= Run_End (S, I))));

   function Inverse (A : Slots) return Positions
   with
     Pre  =>
       A'First = 1
       and then A'Last in 1 .. BWT.Max_Length / 2
       and then (for all V of A => V in A'Range)
       and then Pairs.Distinct (A),
     Post =>
       Inverse'Result'First = 1
       and then Inverse'Result'Last = A'Last
       and then (for all I in A'Range =>
                   Inverse'Result (I) in A'Range
                   and then A (Inverse'Result (I)) = I
                   and then Inverse'Result (A (I)) = I);
end BWT_Induced.Suffixes.Fast.Codes;
