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
       Snapshot (G) = Next (Snapshot (G'Old)) and then Value = Snapshot (G);

   subtype Limit is Word range 1 .. Word'Last;
   type Sample (Available : Boolean := False) is record
      Draws : Natural;
      case Available is
         when True =>
            Value : Word;

         when False =>
            null;
      end case;
   end record;

   --  Divide 2**32 into Bound complete buckets of equal size. Values
   --  in the incomplete tail have a bucket number at least Bound.
   function Bucket (Raw : Word; Bound : Limit) return Word
   is (Word (Long_Long_Integer (Raw) / (2**32 / Long_Long_Integer (Bound))));

   function State_After (Seed : Word; Count : Natural) return Word
   is (if Count = 0 then Seed else Next (State_After (Seed, Count - 1)))
   with Ghost => Static, Subprogram_Variant => (Decreases => Count);

   --  Return the first accepted bucket, or consume exactly Budget draws.
   procedure Draw_Below
     (G      : in out Generator;
      Bound  : Limit;
      Budget : Natural;
      Result : out Sample)
   with
     Global => null,
     Pre    => not Result'Constrained,
     Post   =>
       (Static =>
          Result.Draws <= Budget
          and then Snapshot (G) = State_After (Snapshot (G'Old), Result.Draws)
          and then (if Result.Available
                    then
                      Result.Draws > 0
                      and then Result.Value < Bound
                      and then Result.Value = Bucket (Snapshot (G), Bound)
                    else Result.Draws = Budget)
          and then (for all I in
                      1 .. Result.Draws - Boolean'Pos (Result.Available) =>
                      Bucket (State_After (Snapshot (G'Old), I), Bound)
                      >= Bound));
private
   type Generator is record
      State : Word := 0;
   end record;
end Seeded_Random;
