package body Kernels
  with SPARK_Mode
is
   function Distance (A, B : String) return Natural is
      type Costs is array (Natural range <>) of Natural;
      Row             : Costs (0 .. B'Length) := [others => 0];
      Diagonal, Above : Natural;
   begin
      for J in Row'Range loop
         Row (J) := J;
         pragma
           Loop_Invariant (for all K in 0 .. J => Row (K) = Cost (A, B, 0, K));
      end loop;
      for I in 1 .. A'Length loop
         pragma
           Loop_Invariant
             (for all K in Row'Range => Row (K) = Cost (A, B, I - 1, K));
         Diagonal := Row (0);
         Row (0) := I;
         for J in 1 .. B'Length loop
            pragma Loop_Invariant (Diagonal = Cost (A, B, I - 1, J - 1));
            pragma
              Loop_Invariant
                (for all K in 0 .. J - 1 => Row (K) = Cost (A, B, I, K));
            pragma
              Loop_Invariant
                (for all K in J .. B'Length =>
                   Row (K) = Cost (A, B, I - 1, K));
            Above := Row (J);
            Row (J) :=
              Natural'Min
                (1 + Natural'Min (Above, Row (J - 1)),
                 Diagonal + Boolean'Pos (A (I) /= B (J)));
            Diagonal := Above;
         end loop;
      end loop;
      return Row (B'Length);
   end Distance;

   function LCP (S : String; A, B : Positive) return Natural is
      Limit : constant Positive := S'Last - Positive'Max (A, B) + 1;
   begin
      for I in 0 .. Limit - 1 loop
         if S (A + I) /= S (B + I) then
            return I;
         end if;
         pragma Loop_Invariant (for all K in 0 .. I => S (A + K) = S (B + K));
      end loop;
      return Limit;
   end LCP;

   function Places (V : Unsigned_64) return Positive is
      Q : Unsigned_64 := V;
   begin
      for I in 1 .. 19 loop
         pragma Loop_Invariant (Length (V, 20) = I - 1 + Length (Q, 21 - I));
         if Q < 10 then
            return I;
         end if;
         Q := Q / 10;
      end loop;
      return 20;
   end Places;
end Kernels;
