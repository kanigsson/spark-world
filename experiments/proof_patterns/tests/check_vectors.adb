with Clients;     use Clients;
with Test_Checks; use Test_Checks;
with Vectors;     use Vectors;

procedure Check_Vectors is
   procedure Expect (V : Vector; S : String) is
   begin
      Check (Length (V) = S'Length);
      for I in S'Range loop
         Check (Element (V, I) = S (I));
      end loop;
   end Expect;

   S     : String (1 .. Capacity) := [others => 'a'];
   Kept  : String (S'Range);
   Count : Natural := 0;
   A, B  : Vector;
   Last  : Character;
begin
   Start ("vector clients");
   for N in 0 .. Capacity loop
      if N > 0 then
         S (N) := Character'Val (N mod 5);
         if S (N) /= Character'Val (0) then
            Count := Count + 1;
            Kept (Count) := S (N);
         end if;
      end if;
      declare
         Prefix : constant String := S (1 .. N);
      begin
         A := Empty;
         Extend (A, Prefix);
         Expect (A, Prefix);
         Expect (Filter (Prefix, Character'Val (0)), Kept (1 .. Count));
         if N < Capacity then
            Cancel (A, 'x');
            Expect (A, Prefix);
            Read_Last (A, 'y', Last);
            Check (Last = 'y');
            Expect (A, Prefix & 'y');
            Build_Both (Prefix, 'z', A, B);
            Expect (A, Prefix & 'z');
            Expect (B, Prefix & 'z');
            Pop (A);
            if N > 0 then
               Preserve (A, (N + 1) / 2, 'p');
               Expect (A, Prefix & 'p');
               Pop (A);
            end if;
            if N <= Capacity - 2 then
               Push_Two (A, 'x', 'y');
               Expect (A, Prefix & "xy");
            end if;
         end if;
      end;
   end loop;
   Expect (Filter ("aaaa", 'a'), "");
   Expect (Filter ("abcd", 'x'), "abcd");
   Report;
end Check_Vectors;
