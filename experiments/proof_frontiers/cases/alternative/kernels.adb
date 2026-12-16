package body Kernels
  with SPARK_Mode
is
   function Distance (A, B : String) return Natural is
      type Costs is array (Natural range <>) of Natural;
      Previous, Current : Costs (0 .. B'Length) := [others => 0];
   begin
      for J in Previous'Range loop
         Previous (J) := J;
         pragma
           Loop_Invariant
             (for all K in 0 .. J => Previous (K) = Cost (A, B, 0, K));
      end loop;
      for I in 1 .. A'Length loop
         pragma
           Loop_Invariant
             (for all K in Previous'Range =>
                Previous (K) = Cost (A, B, I - 1, K));
         Current (0) := I;
         for J in 1 .. B'Length loop
            Current (J) :=
              Natural'Min
                (1 + Natural'Min (Previous (J), Current (J - 1)),
                 Previous (J - 1) + Boolean'Pos (A (I) /= B (J)));
            pragma
              Loop_Invariant
                (for all K in 0 .. J => Current (K) = Cost (A, B, I, K));
         end loop;
         Previous := Current;
      end loop;
      return Previous (B'Length);
   end Distance;

   function LCP (S : String; A, B : Positive) return Natural is
      Limit : constant Positive := S'Last - Positive'Max (A, B) + 1;
      N     : Natural := 0;
   begin
      while Limit - N >= 2
        and then S (A + N) = S (B + N)
        and then S (A + N + 1) = S (B + N + 1)
      loop
         N := N + 2;
         pragma Loop_Variant (Increases => N);
         pragma Loop_Invariant (N <= Limit);
         pragma
           Loop_Invariant (for all K in 0 .. N - 1 => S (A + K) = S (B + K));
      end loop;
      if N < Limit and then S (A + N) = S (B + N) then
         N := N + 1;
      end if;
      return N;
   end LCP;

   function Places (V : Unsigned_64) return Positive is
      Q : Unsigned_64 := V;
   begin
      for I in 0 .. 9 loop
         pragma
           Loop_Invariant (Length (V, 20) = 2 * I + Length (Q, 20 - 2 * I));
         if Q < 10 then
            return 2 * I + 1;
         end if;
         if Q < 100 then
            return 2 * I + 2;
         end if;
         exit when I = 9;
         -- Follow two steps of Length so the prover can unfold both.
         Q := Q / 10 / 10;
      end loop;
      return 20;
   end Places;
end Kernels;
