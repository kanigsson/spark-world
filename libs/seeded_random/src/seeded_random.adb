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

   procedure Draw_Below
     (G      : in out Generator;
      Bound  : Limit;
      Budget : Natural;
      Result : out Sample)
   is
      Raw, Candidate : Word;
      Initial        : constant Word := Snapshot (G)
      with Ghost => Static;
   begin
      for I in 1 .. Budget loop
         Draw (G, Raw);
         pragma Assert (Static => Snapshot (G) = State_After (Initial, I));
         Candidate := Bucket (Raw, Bound);
         if Candidate < Bound then
            Result := (True, I, Candidate);
            return;
         end if;
         pragma
           Loop_Invariant (Static => Snapshot (G) = State_After (Initial, I));
         pragma
           Loop_Invariant
             (Static =>
                (for all J in 1 .. I =>
                   Bucket (State_After (Initial, J), Bound) >= Bound));
      end loop;
      pragma Assert (Static => Snapshot (G) = State_After (Initial, Budget));
      Result := (False, Budget);
   end Draw_Below;
end Seeded_Random;
