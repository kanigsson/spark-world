package body Steps
  with SPARK_Mode
is
   function Places (V : Word) return Positive is
      Q : Word := V;
   begin
      for I in 0 .. Pairs - 1 loop
         pragma
           Loop_Invariant
             (Length (V, 2 * Pairs) = 2 * I + Length (Q, 2 * (Pairs - I)));
         if Q < Radix then
            return 2 * I + 1;
         end if;
         if Q < Radix * Radix then
            return 2 * I + 2;
         end if;
         exit when I = Pairs - 1;
         Q := Q / Radix / Radix;
      end loop;
      return 2 * Pairs;
   end Places;

   function Scale (V : Word; N : Natural) return Word is
      Q : Word := V;
   begin
      for I in 1 .. N loop
         Q := Q * (Radix * Radix);
         pragma Loop_Invariant (Q = Shift (V, I));
      end loop;
      return Q;
   end Scale;
end Steps;
