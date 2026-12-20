package body Seeded_Random
  with SPARK_Mode
is
   function Snapshot (G : Generator) return Word
   is (G.State);
   function Start (Seed : Word) return Generator
   is ((State => Seed));

   procedure Draw (G : in out Generator; Value : out Word) is
   begin
      G.State := Next (G.State);
      Value := G.State;
   end Draw;
end Seeded_Random;
