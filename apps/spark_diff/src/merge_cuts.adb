package body Merge_Cuts
  with SPARK_Mode
is
   procedure Build (P : Matches; N, M : Size; Map : out Cut_Map) is
      K : Natural := 0;
   begin
      Map := [others => (False, 0, 0)];
      for I in Map'Range loop
         if K < P'Length and then P (K + 1).X = I / 2 then
            K := K + 1;
         end if;
         Map (I) := At_Gap (P, K, I / 2, N, M, I mod 2 = 1);
         pragma Loop_Invariant (Map (0).Enabled and then Map (0).Position = 0);
         pragma
           Loop_Invariant (In_Block (P, K, I / 2) and then Map (I).Block = K);
         pragma
           Loop_Invariant
             (for all J in 0 .. I =>
                In_Block (P, Map (J).Block, J / 2)
                and then Map (J)
                         = At_Gap (P, Map (J).Block, J / 2, N, M, J mod 2 = 1)
                and then Map (J).Position <= M
                and then (if J > 0
                          then Map (J - 1).Position <= Map (J).Position));
      end loop;
   end Build;
end Merge_Cuts;
