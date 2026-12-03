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

   function Ukkonen (A, B : Sequence; Limit : Count) return Natural is
      N   : constant Count := A'Length;
      M   : constant Count := B'Length;
      Cap : constant Natural := Limit + 1;
      function Low (I : Count) return Integer
      is (Integer'Max (-Limit, -I));
      function High (I : Count) return Integer
      is (Integer'Min (Limit, M - I));
      function Cell (I, J : Count) return Natural
      is (Natural'Min (Cap, Optimum (A, B, I, J, Levenshtein)))
      with Ghost, Pre => I <= N and then J <= M;
   begin
      if abs (N - M) > Limit then
         return Cap;
      end if;
      declare
         --  K = J - I. Scanning upward leaves both old-row inputs intact.
         Band        :
           array (-Integer'Min (N, Limit) .. Integer'Min (M, Limit))
           of Natural := [others => Cap];
         Left, Above : Natural;
         J           : Count;
      begin
         for K in 0 .. High (0) loop
            Band (K) := K;
            pragma
              Loop_Invariant (for all D in 0 .. K => Band (D) = Cell (0, D));
         end loop;
         for I in 1 .. N loop
            pragma
              Loop_Invariant
                (for all D in Low (I - 1) .. High (I - 1) =>
                   Band (D) = Cell (I - 1, I - 1 + D));
            Left := Cap;
            for K in Low (I) .. High (I) loop
               pragma
                 Loop_Invariant
                   (for all D in Low (I) .. K - 1 =>
                      Band (D) = Cell (I, I + D));
               pragma
                 Loop_Invariant
                   (for all D in
                      Integer'Max (K, Low (I - 1)) .. High (I - 1) =>
                      Band (D) = Cell (I - 1, I - 1 + D));
               pragma
                 Loop_Invariant (if I + K > 0 then Left = Cell (I, I + K - 1));
               J := I + K;
               if J = 0 then
                  Left := I;
               else
                  Above :=
                    (if K + 1 <= High (I - 1) then Band (K + 1) else Cap);
                  pragma Assert (Above = Cell (I - 1, J));
                  pragma Assert (Band (K) = Cell (I - 1, J - 1));
                  Left :=
                    Natural'Min
                      (Cap,
                       Natural'Min
                         (1 + Natural'Min (Above, Left),
                          Band (K)
                          + Diagonal_Cost
                              (A (A'First + (I - 1)),
                               B (B'First + (J - 1)),
                               Levenshtein)));
               end if;
               Band (K) := Left;
               pragma Assert (Left = Cell (I, J));
            end loop;
         end loop;
         return Band (M - N);
      end;
   end Ukkonen;
end Sequence_Diffs.Distances;
