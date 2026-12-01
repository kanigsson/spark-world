package body BWT_Induced.Suffixes.Fast.Groups
  with SPARK_Mode
is
   procedure Disjoint (G : Group_List; Used, N : Natural) is
   begin
      for I in 1 .. Used loop
         for J in I + 1 .. Used loop
            pragma
              Loop_Invariant
                (for all Q in I + 1 .. J => G (Q).Last < G (I).First);
         end loop;
         pragma
           Loop_Invariant
             (for all P in 1 .. I =>
                (for all Q in P + 1 .. Used => G (Q).Last < G (P).First));
      end loop;
   end Disjoint;

   procedure Append
     (G : in out Group_List; Used : in out Natural; N, First, Last : Positive)
   is
   begin
      pragma Assert (2 * (Used + 1) <= N - First + 1);
      Used := Used + 1;
      G (Used) := (First, Last);
   end Append;
end BWT_Induced.Suffixes.Fast.Groups;
