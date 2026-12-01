with BWT_Induced.Suffixes.Fast.Finite;
with BWT_Induced.Suffixes.Fast.Order;

private package BWT_Induced.Suffixes.Fast.Induction
  with SPARK_Mode, Ghost
is
   use type Order.Relation;
   type Stream is (Complete, Forward, Backward, Landmarks);

   function Eligible
     (Text : Numbers; First, P : Positive; S : Stream) return Boolean
   is (case S is
         when Complete  => True,
         when Forward   => P > First and then Finite.L_Type (Text, P - 1),
         when Backward  => P > First and then not Finite.L_Type (Text, P - 1),
         when Landmarks =>
           P >= First and then P > 1 and then Finite.Seed (Text, P))
   with
     Pre =>
       Order.Word (Text) and then First in Text'Range and then P in Text'Range;

   function Key_Order
     (Text : Numbers; P, Q : Positive; S : Stream) return Order.Relation
   is (if S = Complete
       then Order.Compare (Text, P, Q)
       else Order.Fragment (Text, P, Q, S = Forward))
   with
     Pre =>
       Order.Word (Text) and then P in Text'Range and then Q in Text'Range;

   --  Stable induction preserves text order within an equal fragment class.
   function LE (Text : Numbers; P, Q : Positive; S : Stream) return Boolean
   is (Key_Order (Text, P, Q, S) = Order.Less
       or else (Key_Order (Text, P, Q, S) = Order.Equal and then P <= Q))
   with
     Pre =>
       Order.Word (Text) and then P in Text'Range and then Q in Text'Range;

   procedure Total_Order (Text : Numbers; P, Q : Positive; S : Stream)
   with
     Pre  =>
       Order.Word (Text) and then P in Text'Range and then Q in Text'Range,
     Post =>
       (if P = Q
        then LE (Text, P, Q, S)
        else LE (Text, P, Q, S) /= LE (Text, Q, P, S));

   procedure Transitive (Text : Numbers; P, Q, R : Positive; S : Stream)
   with
     Pre  =>
       Order.Word (Text)
       and then P in Text'Range
       and then Q in Text'Range
       and then R in Text'Range
       and then LE (Text, P, Q, S)
       and then LE (Text, Q, R, S),
     Post => LE (Text, P, R, S);

   function Rank
     (Text : Numbers; First, P : Positive; S : Stream; Through : Natural)
      return Natural
   is (if Through = 0
       then 0
       else
         Rank (Text, First, P, S, Through - 1)
         + Boolean'Pos
             (Eligible (Text, First, Through, S)
              and then LE (Text, Through, P, S)))
   with
     Pre                =>
       Order.Word (Text)
       and then First in Text'Range
       and then P in Text'Range
       and then Through <= Text'Length,
     Post               => Rank'Result <= Through,
     Subprogram_Variant => (Decreases => Through);

   procedure Rank_Order (Text : Numbers; First, P, Q : Positive; S : Stream)
   with
     Pre  =>
       Order.Word (Text)
       and then First in Text'Range
       and then P in Text'Range
       and then Q in Text'Range
       and then Eligible (Text, First, P, S)
       and then Eligible (Text, First, Q, S),
     Post =>
       (Rank (Text, First, P, S, Text'Last)
        = Rank (Text, First, Q, S, Text'Last))
       = (P = Q)
       and then (Rank (Text, First, P, S, Text'Last)
                 <= Rank (Text, First, Q, S, Text'Last))
                = LE (Text, P, Q, S);

   procedure Prepend (Text : Numbers; P, Q : Positive; S : Stream)
   with
     Pre  =>
       Order.Word (Text)
       and then Text'Length >= 2
       and then P in 1 .. Text'Last - 1
       and then Q in 1 .. Text'Last - 1
       and then Text (P) = Text (Q)
       and then Finite.L_Type (Text, P) = Finite.L_Type (Text, Q)
       and then (S /= Forward or else Finite.L_Type (Text, P)),
     Post =>
       (if S = Complete
        then
          Key_Order (Text, P, Q, S) = Key_Order (Text, P + 1, Q + 1, Complete)
        else
          Key_Order (Text, P, Q, S)
          = Key_Order
              (Text,
               P + 1,
               Q + 1,
               (if Finite.L_Type (Text, P) then Forward else Backward)));

   function At_Ranks (Text : Numbers; SA : Slots) return Boolean
   is (Order.Word (Text)
       and then Text'Length >= 2
       and then SA'First = 1
       and then SA'Last = Text'Last
       and then (for all I in SA'Range =>
                   SA (I) in Text'Range
                   and then Rank (Text, 1, SA (I), Complete, Text'Last) = I));

   procedure Complete_Order (Text : Numbers; SA : Slots)
   with Pre => At_Ranks (Text, SA), Post => Finite.Sorted (Text, SA);
end BWT_Induced.Suffixes.Fast.Induction;
