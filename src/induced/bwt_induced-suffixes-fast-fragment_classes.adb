package body BWT_Induced.Suffixes.Fast.Fragment_Classes
  with SPARK_Mode
is
   procedure Ordered_Pair
     (Text  : Numbers;
      First : Positive;
      Rows  : Positions;
      S     : D.Phase;
      J, K  : Positive) is
   begin
      I.Rank_Order (Text, First, Rows (J), Rows (K), S);
   end Ordered_Pair;

   procedure Between
     (Text    : Numbers;
      First   : Positive;
      Rows    : Positions;
      S       : D.Phase;
      Forward : Boolean;
      J, K    : Positive) is
   begin
      if J < K then
         if Forward then
            Between (Text, First, Rows, S, True, J, K - 1);
            Ordered_Pair (Text, First, Rows, S, J, K - 1);
            Ordered_Pair (Text, First, Rows, S, K - 1, K);
            O.Fragment_Transitive
              (Text, Rows (J), Rows (K - 1), Rows (K), S = I.Forward);
         else
            Between (Text, First, Rows, S, False, J + 1, K);
            Ordered_Pair (Text, First, Rows, S, J, J + 1);
            Ordered_Pair (Text, First, Rows, S, J + 1, K);
            O.Fragment_Transitive
              (Text, Rows (J), Rows (J + 1), Rows (K), S = I.Forward);
         end if;
      end if;
   end Between;
end BWT_Induced.Suffixes.Fast.Fragment_Classes;
