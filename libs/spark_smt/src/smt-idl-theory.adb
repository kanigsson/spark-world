with SMT.IDL.Relaxation; use SMT.IDL.Relaxation;
with SMT.IDL.Cycles;

package body SMT.IDL.Theory
  with SPARK_Mode
is
   procedure Explain
     (A    : Atom_Array;
      F, M : SAT.Assignment;
      S    : State;
      Last : Positive;
      R    : out Result)
   with
     Pre  =>
       S'Last >= 1
       and then Invariant (A, F, M, S, S'Last)
       and then Last in S'Range
       and then S (Last).Changed = S'Last
       and then R.Nodes = S'Last
       and then R.Atom_Count = A'Last,
     Post => Correct (A, F, M, R)
   is
      K : Positive;
   begin
      R.Consistent := False;
      R.Values := [others => 0];
      Cycles.Extract (A, F, M, S, Last, R.Edges, K);
      R.Used := K;
      R.Conflict := [others => False];
      for J in 1 .. K loop
         R.Conflict (R.Edges (J)) := True;
         pragma
           Loop_Invariant
             (for all I in A'Range => (if R.Conflict (I) then F (I)));
         pragma
           Loop_Invariant (for all I in 1 .. J => R.Conflict (R.Edges (I)));
      end loop;
   end Explain;

   procedure Witness
     (A : Atom_Array; F, M : SAT.Assignment; S : State; R : out Result)
   with
     Pre  =>
       Fits (A, F, M, S, 0)
       and then R.Nodes = S'Last
       and then R.Atom_Count = A'Last
       and then (for all I in A'Range =>
                   (if F (I) then Settled (Select_Edge (A (I), M (I)), S))),
     Post => Correct (A, F, M, R)
   is
   begin
      R.Consistent := True;
      R.Values := [others => 0];
      R.Conflict := [others => False];
      R.Edges := [others => 1];
      R.Used := 0;
      for V in R.Values'Range loop
         R.Values (V) := S (V).Cost;
         pragma
           Loop_Invariant (for all J in 1 .. V => R.Values (J) = S (J).Cost);
      end loop;
      for I in A'Range loop
         pragma
           Loop_Invariant
             (for all J in 1 .. I =>
                (if F (J)
                 then
                   (R.Values (A (J).X) - R.Values (A (J).Y) <= A (J).Bound)
                   = M (J)));
      end loop;
   end Witness;

   function Extend
     (Atoms : Atom_Array; Fixed, Model : SAT.Assignment; Seed : Value_Array)
      return Result
   is
      Prev, Next : State (Seed'Range);
      Last       : Natural := 0;
      R          : Result (Seed'Last, Atoms'Last);
   begin
      for V in Seed'Range loop
         if Seed (V) in -2**51 .. 0 then
            Prev (V).Cost := Seed (V);
         end if;
         pragma
           Loop_Invariant
             (for all J in Seed'Range =>
                Prev (J).Changed = 0
                and Prev (J).Via = 0
                and Prev (J).Cost >= -2**51);
      end loop;
      for Pass in Seed'Range loop
         Step (Atoms, Fixed, Model, Pass, Prev, Next, Last);
         Prev := Next;
         exit when Last = 0;
         pragma Loop_Invariant (Invariant (Atoms, Fixed, Model, Prev, Pass));
         pragma
           Loop_Invariant
             (Last in Seed'Range and then Prev (Last).Changed = Pass);
      end loop;
      if Last = 0 then
         Witness (Atoms, Fixed, Model, Prev, R);
      else
         Explain (Atoms, Fixed, Model, Prev, Last, R);
      end if;
      return R;
   end Extend;
end SMT.IDL.Theory;
