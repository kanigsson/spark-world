package body Sequence_Diffs.Distances
  with SPARK_Mode
is
   function Reference (A, B : Sequence; Metric : Edit_Metric) return Natural is
      type Costs is array (Natural range <>) of Natural;
      Row             : Costs (0 .. B'Length) := [others => 0];
      Diagonal, Above : Natural;
   begin
      for J in Row'Range loop
         Row (J) := J;
         pragma
           Loop_Invariant
             (for all K in 0 .. J => Row (K) = Optimum (A, B, 0, K, Metric));
      end loop;
      for I in 1 .. A'Length loop
         pragma
           Loop_Invariant
             (for all K in Row'Range =>
                Row (K) = Optimum (A, B, I - 1, K, Metric));
         Diagonal := Row (0);
         Row (0) := I;
         for J in 1 .. B'Length loop
            pragma
              Loop_Invariant (Diagonal = Optimum (A, B, I - 1, J - 1, Metric));
            pragma
              Loop_Invariant
                (for all K in 0 .. J - 1 =>
                   Row (K) = Optimum (A, B, I, K, Metric));
            pragma
              Loop_Invariant
                (for all K in J .. B'Length =>
                   Row (K) = Optimum (A, B, I - 1, K, Metric));
            Above := Row (J);
            Row (J) :=
              Natural'Min
                (1 + Natural'Min (Above, Row (J - 1)),
                 Diagonal
                 + Diagonal_Cost
                     (A (A'First + (I - 1)), B (B'First + (J - 1)), Metric));
            Diagonal := Above;
         end loop;
      end loop;
      return Row (B'Length);
   end Reference;
end Sequence_Diffs.Distances;
