package body BWT_Induced.Suffixes.Fast.Induction
  with SPARK_Mode
is
   procedure Total_Order (Text : Numbers; P, Q : Positive; S : Stream) is
   begin
      if S = Complete then
         Order.Reverse_Order (Text, P, Q);
      else
         Order.Fragment_Reverse (Text, P, Q, S = Forward);
      end if;
   end Total_Order;

   procedure Transitive (Text : Numbers; P, Q, R : Positive; S : Stream) is
   begin
      if S = Complete then
         Order.Transitive (Text, P, Q, R);
      else
         Order.Fragment_Transitive (Text, P, Q, R, S = Forward);
      end if;
   end Transitive;

   procedure Strict_Rank (Text : Numbers; First, P, Q : Positive; S : Stream)
   with
     Pre  =>
       Order.Word (Text)
       and then First in Text'Range
       and then P in Text'Range
       and then Q in Text'Range
       and then Eligible (Text, First, Q, S)
       and then P /= Q
       and then LE (Text, P, Q, S),
     Post =>
       Rank (Text, First, P, S, Text'Last)
       < Rank (Text, First, Q, S, Text'Last)
   is
   begin
      Total_Order (Text, P, Q, S);
      for I in 1 .. Text'Last loop
         if LE (Text, I, P, S) then
            Transitive (Text, I, P, Q, S);
         end if;
         pragma
           Loop_Invariant
             (Rank (Text, First, P, S, I) <= Rank (Text, First, Q, S, I));
         pragma
           Loop_Invariant
             (if I >= Q
                then
                  Rank (Text, First, P, S, I) < Rank (Text, First, Q, S, I));
      end loop;
   end Strict_Rank;

   procedure Rank_Order (Text : Numbers; First, P, Q : Positive; S : Stream) is
   begin
      Total_Order (Text, P, Q, S);
      if P /= Q then
         if LE (Text, P, Q, S) then
            Strict_Rank (Text, First, P, Q, S);
         else
            Strict_Rank (Text, First, Q, P, S);
         end if;
      end if;
   end Rank_Order;

   procedure Prepend (Text : Numbers; P, Q : Positive; S : Stream) is
   begin
      null;
   end Prepend;

   procedure Complete_Order (Text : Numbers; SA : Slots) is
   begin
      for I in SA'Range loop
         for J in I + 1 .. SA'Last loop
            Rank_Order (Text, 1, SA (I), SA (J), Complete);
            Order.Finite_Order (Text, SA (I), SA (J));
            pragma
              Loop_Invariant
                (for all R in I + 1 .. J =>
                   SA (I) /= SA (R) and then Finite_LE (Text, SA (I), SA (R)));
         end loop;
         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (for all Q in P + 1 .. SA'Last =>
                   SA (P) /= SA (Q)
                   and then Finite_LE (Text, SA (P), SA (Q))));
      end loop;
   end Complete_Order;
end BWT_Induced.Suffixes.Fast.Induction;
