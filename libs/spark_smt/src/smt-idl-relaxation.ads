with SAT;

private package SMT.IDL.Relaxation
  with SPARK_Mode, Always_Terminates
is
   type Label is record
      Cost    : Long_Long_Integer range -2**52 .. 0 := 0;
      Changed : Natural range 0 .. Max_Nodes := 0;
      Via     : Natural := 0;
   end record;
   type State is array (Positive range <>) of Label;

   function Fits
     (A : Atom_Array; F, M : SAT.Assignment; S : State; Pass : Natural)
      return Boolean
   is (S'First = 1
       and then Pass <= S'Last
       and then Valid (S'Last, A)
       and then Covers (A, F)
       and then Covers (A, M))
   with Ghost;

   --  Each predecessor edge is either tight with a strictly older
   --  predecessor, or slack because the predecessor improved later.
   --  Its age is at most one pass behind the current vertex.
   function Linked
     (A : Atom_Array; F, M : SAT.Assignment; S : State; V : Positive)
      return Boolean
   is (if S (V).Changed = 0
       then S (V).Via = 0
       else
         S (V).Via in A'Range
         and then F (S (V).Via)
         and then (declare
                     E : constant Atom :=
                       Select_Edge (A (S (V).Via), M (S (V).Via));
                   begin
                     E.X = V
                     and then S (V).Changed <= S (E.Y).Changed + 1
                     and then S (V).Cost >= S (E.Y).Cost + E.Bound
                     and then (if S (V).Cost = S (E.Y).Cost + E.Bound
                               then S (E.Y).Changed < S (V).Changed)))
   with Ghost, Pre => Fits (A, F, M, S, 0) and then V in S'Range;

   function Settled (E : Atom; S : State) return Boolean
   is (S (E.X).Cost <= S (E.Y).Cost + E.Bound)
   with Ghost, Pre => E.X in S'Range and then E.Y in S'Range;

   function Invariant
     (A : Atom_Array; F, M : SAT.Assignment; S : State; Pass : Natural)
      return Boolean
   is (Fits (A, F, M, S, Pass)
       and then (for all V in S'Range =>
                   S (V).Changed <= Pass
                   and S (V).Cost
                       >= -2**51 - Long_Long_Integer (Pass) * Magnitude
                   and Linked (A, F, M, S, V))
       and then (for all I in A'Range =>
                   (if F (I)
                      and then S (Select_Edge (A (I), M (I)).Y).Changed < Pass
                    then Settled (Select_Edge (A (I), M (I)), S))))
   with Ghost;

   procedure Step
     (A    : Atom_Array;
      F, M : SAT.Assignment;
      Pass : Positive;
      Prev : State;
      Next : out State;
      Last : out Natural)
   with
     Pre  =>
       Invariant (A, F, M, Prev, Pass - 1)
       and then Pass <= Prev'Last
       and then Next'First = 1
       and then Next'Last = Prev'Last,
     Post =>
       Invariant (A, F, M, Next, Pass)
       and then (if Last = 0
                 then
                   (for all I in A'Range =>
                      (if F (I)
                       then Settled (Select_Edge (A (I), M (I)), Next)))
                 else Last in Next'Range and then Next (Last).Changed = Pass);
end SMT.IDL.Relaxation;
