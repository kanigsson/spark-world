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

   function Owners (G : Group_List; Used, N : Natural) return Slots is
      Result : Slots (1 .. N) := [others => 0];
   begin
      Disjoint (G, Used, N);
      for H in 1 .. Used loop
         Result (G (H).First .. G (H).Last) := [others => H];
         pragma
           Loop_Invariant
             (for all I in 1 .. N =>
                Result (I) in 0 .. H
                and then (if Result (I) > 0
                          then
                            I in G (Result (I)).First .. G (Result (I)).Last));
         pragma
           Loop_Invariant
             (for all J in 1 .. H =>
                (for all I in G (J).First .. G (J).Last => Result (I) = J));
      end loop;
      return Result;
   end Owners;

   procedure Append
     (G : in out Group_List; Used : in out Natural; N, First, Last : Positive)
   is
   begin
      pragma Assert (2 * (Used + 1) <= N - First + 1);
      Used := Used + 1;
      G (Used) := (First, Last);
   end Append;
end BWT_Induced.Suffixes.Fast.Groups;
