with Attempts;         use Attempts;
with Capacity_Clients; use Capacity_Clients;
with Test_Checks;      use Test_Checks;
with Vectors;          use Vectors;

procedure Check_Capacity is
   procedure Expect (V : Vector; S : String) is
   begin
      Check (Length (V) = S'Length);
      for I in S'Range loop
         Check (Element (V, I) = S (I));
      end loop;
   end Expect;

   Base     : Vector := Empty;
   Text     : constant String (1 .. Capacity) :=
     [for I in 1 .. Capacity => Character'Val (I)];
   A, B     : Vector;
   Accepted : Boolean;
begin
   Start ("bounded append");
   for N in 0 .. Capacity loop
      declare
         Expected : String (1 .. Capacity) := [others => 'x'];
      begin
         Expected (1 .. N) := Text (1 .. N);
         Compare (Base, 'x', A, B, Accepted);
         Check (Accepted = (N < Capacity));
         Expect (A, Expected (1 .. Natural'Min (Capacity, N + 1)));
         Expect (B, Expected (1 .. Natural'Min (Capacity, N + 1)));

         A := Base;
         B := Base;
         Guarded (A, 'x', Accepted);
         Check (not Accepted);
         Reported (B, 'x', Accepted);
         Check (not Accepted);
         Expect (A, Expected);
         Expect (B, Expected);

         -- Retry with a different character to expose an overwritten last slot.
         Try_Push (B, 'y', Accepted);
         Check (not Accepted);
         Expect (B, Expected);
         Pop (B);
         Try_Push (B, 'z', Accepted);
         Check (Accepted);
         Expected (Capacity) := 'z';
         Expect (B, Expected);
      end;
      if N < Capacity then
         Push (Base, Text (N + 1));
      end if;
   end loop;
   Report;
end Check_Capacity;
