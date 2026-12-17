with Reverse_Clients; use Reverse_Clients;
with Test_Checks;     use Test_Checks;
with Vectors;         use Vectors;

procedure Check_Reversals is
   procedure Exercise (Text : String) is
      Input : Vector := Empty;
      A, B  : Vector;
   begin
      for X of Text loop
         Push (Input, X);
      end loop;

      -- Leave a nonblank character outside the model of each shorter input.
      for N in reverse 0 .. Text'Length loop
         Compare (Input, A, B);
         Check (Length (A) = N);
         Check (Length (B) = N);
         for K in 1 .. N loop
            Check (Element (A, K) = Text (N + 1 - K));
            Check (Element (B, K) = Text (N + 1 - K));
         end loop;
         if N > 0 then
            Pop (Input);
         end if;
      end loop;
   end Exercise;

   Distinct, Repeated : String (1 .. Capacity);
begin
   Start ("vector reversals");
   for K in Distinct'Range loop
      Distinct (K) := Character'Val (K + 32);
      Repeated (K) := Character'Val (Character'Pos ('a') + K mod 3);
   end loop;
   Exercise (Distinct);
   Exercise (Repeated);
   Report;
end Check_Reversals;
