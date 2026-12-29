with SPARK.Containers.Functional.Infinite_Sequences;
with Signals; use Signals;

package Cycles
  with SPARK_Mode
is
   package Colors is new
     SPARK.Containers.Functional.Infinite_Sequences (Color);
   use Colors;

   type State is record
      Current : Color;
      Past    : Sequence;
   end record;

   function Advance (S : State) return State
   is (declare
         Next : constant Color :=
           (case S.Current is
              when Red   => Green,
              when Green => Amber,
              when Amber => Red);
       begin
         (S with delta Current => Next, Past => Add (S.Past, S.Current)));

   procedure Lemma_Advance (S : State)
   with
     Ghost,
     Global => null,
     Post   =>
       Advance (S).Current /= S.Current
       and then S.Past < Advance (S).Past
       and then (if S.Past = Sequence'([])
                 then Advance (S).Past = Sequence'([S.Current]));
end Cycles;
