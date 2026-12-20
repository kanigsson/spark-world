--  Reproducible test and simulation data. Never use for secrets.

package Seeded_Random
  with Pure, SPARK_Mode, Always_Terminates
is
   type Word is mod 2**32;
   type Generator is private;

   function Snapshot (G : Generator) return Word;

   --  Any word, including zero or a previous Snapshot, is a valid seed.
   function Start (Seed : Word) return Generator
   with Post => Snapshot (Start'Result) = Seed;

   function Next (Seed : Word) return Word
   is (1_664_525 * Seed + 1_013_904_223);

   procedure Draw (G : in out Generator; Value : out Word)
   with
     Global => null,
     Post   =>
       Snapshot (G) = Next (Snapshot (G)'Old) and then Value = Snapshot (G);
private
   type Generator is record
      State : Word := 0;
   end record;
end Seeded_Random;
