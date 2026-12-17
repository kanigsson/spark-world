with Sorted_Clients; use Sorted_Clients;
with Sorted_Vectors; use Sorted_Vectors;
with Test_Checks;    use Test_Checks;

procedure Check_Sorted is
   Base : Vector;
   Text : constant String (1 .. Capacity) :=
     [for K in 1 .. Capacity => Character'Val (32 + 2 * ((K - 1) / 3))];

   procedure Exercise_Insert (N : Natural; I : Positive; X : Character) is
      Expected : constant String := Text (1 .. I - 1) & X & Text (I .. N);
      V        : Vector := Base;
   begin
      Insert (V, I, X);
      Check (Contents (V) = Expected);
      for K in 1 .. N loop
         V := Base;
         After_Insert (V, I, X, K);
         Check (Contents (V) = Expected);
      end loop;
      Delete (V, I);
      Check (Contents (V) = Text (1 .. N));
   end Exercise_Insert;

   procedure Exercise_Delete (N, I : Positive) is
      Expected : constant String := Text (1 .. I - 1) & Text (I + 1 .. N);
      V        : Vector := Base;
   begin
      Delete (V, I);
      Check (Contents (V) = Expected);
      for K in 1 .. N - 2 loop
         V := Base;
         After_Delete (V, I, K);
         Check (Contents (V) = Expected);
      end loop;
   end Exercise_Delete;
begin
   Start ("sorted vectors");
   for N in 0 .. Capacity loop
      Check (Contents (Base) = Text (1 .. N));
      for I in 1 .. N loop
         Exercise_Delete (N, I);
      end loop;
      if N < Capacity then
         for I in 1 .. N + 1 loop
            -- Both bounds fit, including ties and the two end positions.
            Exercise_Insert
              (N, I, (if I = 1 then Character'First else Text (I - 1)));
            Exercise_Insert
              (N, I, (if I > N then Character'Last else Text (I)));
            if I > 1 and then I <= N and then Text (I - 1) < Text (I) then
               Exercise_Insert (N, I, Character'Succ (Text (I - 1)));
            end if;
         end loop;
         Insert (Base, N + 1, Text (N + 1));
      end if;
   end loop;
   Report;
end Check_Sorted;
