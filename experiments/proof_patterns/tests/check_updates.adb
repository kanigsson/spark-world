with Test_Checks;    use Test_Checks;
with Update_Clients; use Update_Clients;
with Vectors;        use Vectors;

procedure Check_Updates is
   procedure Expect (V : Vector; S : String) is
   begin
      Check (Length (V) = S'Length);
      for K in S'Range loop
         Check (Element (V, K) = S (K));
      end loop;
   end Expect;

   Base   : Vector := Empty;
   Text   : String (1 .. Capacity);
   V      : Vector;
   Result : Character;
begin
   Start ("vector updates");
   for N in Text'Range loop
      -- Distinct values expose moves in either direction.
      Text (N) := Character'Val (N);
      Push (Base, Text (N));
      declare
         Expected : String (1 .. N);
      begin
         for I in Expected'Range loop
            Expected := Text (1 .. N);
            V := Base;
            Read_Back (V, I, 'x', Result);
            Check (Result = 'x');
            Expected (I) := 'x';
            Expect (V, Expected);

            Overwrite (V, I, 'y', 'z');
            Expected (I) := 'z';
            Expect (V, Expected);

            for J in Expected'Range loop
               V := Base;
               Expected := Text (1 .. N);
               if I /= J then
                  Preserve (V, I, J, 'p');
                  Expected (I) := 'p';
                  Check (Element (V, J) = Text (J));
               end if;

               -- Include self-swaps, even on a singleton.
               declare
                  Saved : constant Character := Expected (I);
               begin
                  Expected (I) := Expected (J);
                  Expected (J) := Saved;
               end;
               Swap (V, I, J);
               Expect (V, Expected);

               -- Each Fill executes a quantified invariant after every write.
               if I <= J and then (N <= 8 or N = Capacity or I + J = N + 1)
               then
                  V := Base;
                  Expected := Text (1 .. N);
                  Expected (I .. J) := [others => 'f'];
                  Fill (V, I, J, 'f');
                  Expect (V, Expected);
               end if;
            end loop;
         end loop;
      end;
   end loop;
   Report;
end Check_Updates;
