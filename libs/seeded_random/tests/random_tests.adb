with Seeded_Random; use Seeded_Random;
with Test_Checks;   use Test_Checks;

procedure Random_Tests is
   type Sequence is array (Positive range <>) of Word;
   procedure Verify (Seed : Word; Reference : Sequence) is
      G        : Generator := Start (Seed);
      Restored : Generator;
      A, B     : Word;
   begin
      Check (Snapshot (G) = Seed);
      for Expected of Reference loop
         Draw (G, A);
         Check (A = Expected);
      end loop;
      Restored := Start (Snapshot (G));
      for I in 1 .. 1000 loop
         Draw (G, A);
         Draw (Restored, B);
         Check (A = B);
      end loop;
   end Verify;

   procedure Test_Buckets is
      G      : Generator := Start (0);
      R      : Sample;
      Hard   : constant Limit := 2**31 + 1;
      Bounds : constant Sequence :=
        [1, 2, 3, 7, 16, 255, 65_537, Hard, Word'Last];
      Seed   : Word;
   begin
      Draw_Below (G, 7, 0, R);
      Check (R = (False, 0) and then Snapshot (G) = 0);
      Draw_Below (G, 1, 1, R);
      Check (R = (True, 1, 0));
      Draw_Below (G, 2, 1, R);
      Check (R = (True, 1, 0));
      Seed := Snapshot (G);
      Draw_Below (G, Hard, 2, R);
      Check (R = (False, 2) and then Snapshot (G) = 2868466484);
      G := Start (Seed);
      Draw_Below (G, Hard, 3, R);
      Check (R = (True, 3, 1649599747));
      Check (Bucket (Word'Last, Word'Last) = Word'Last);
      for Bound of Bounds loop
         for Budget in 0 .. 5 loop
            for I in 1 .. 100 loop
               Seed := Snapshot (G);
               Draw_Below (G, Bound, Budget, R);
               for J in 1 .. R.Draws loop
                  Seed := Next (Seed);
                  if J /= R.Draws or not R.Available then
                     Check (Bucket (Seed, Bound) >= Bound);
                  end if;
               end loop;
               Check (Seed = Snapshot (G));
               Check
                 (if R.Available
                  then
                    R.Draws in 1 .. Budget
                    and then R.Value < Bound
                    and then R.Value = Bucket (Seed, Bound)
                  else R.Draws = Budget);
            end loop;
         end loop;
      end loop;
   end Test_Buckets;
begin
   Start ("Seeded random");
   Verify (0, [1013904223, 1196435762, 3519870697, 2868466484, 1649599747]);
   Verify (17, [1042201148, 3524153451, 1973856974, 1276228565, 3066622768]);
   Verify
     (Word'Last, [1012239698, 806866057, 579071060, 2709482403, 3082116262]);
   Test_Buckets;
   Report;
end Random_Tests;
