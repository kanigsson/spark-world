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
begin
   Start ("Seeded random");
   Verify (0, [1013904223, 1196435762, 3519870697, 2868466484, 1649599747]);
   Verify (17, [1042201148, 3524153451, 1973856974, 1276228565, 3066622768]);
   Verify
     (Word'Last, [1012239698, 806866057, 579071060, 2709482403, 3082116262]);
   Report;
end Random_Tests;
