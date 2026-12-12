with SAT; use SAT;

package SMT.Gates
  with SPARK_Mode, Always_Terminates
is
   type Operator is (Conjunction, Disjunction, Exclusive_Or, Conditional);
   type Definition is record
      Literals : Literal_Array (1 .. 12);
      Ends     : End_Array (1 .. 4);
      Count    : Positive range 1 .. 4;
   end record;

   function Encode
     (Op : Operator; A, B, C, Output : Literal) return Definition;

   function Value (Op : Operator; A, B, C : Boolean) return Boolean
   is (case Op is
         when Conjunction  => A and B,
         when Disjunction  => A or B,
         when Exclusive_Or => A xor B,
         when Conditional  => (if A then B else C));

   --  Both directions for every assignment, including aliased inputs.
   procedure Equivalence
     (Op : Operator; A, B, C, Output : Literal; M : Assignment)
   with
     Ghost,
     Pre  =>
       M'First = 1
       and then M'Last <= Max_Variables
       and then abs A in M'Range
       and then abs B in M'Range
       and then abs C in M'Range
       and then abs Output in M'Range,
     Post =>
       (declare
          D : constant Definition := Encode (Op, A, B, C, Output);
          L : Literal_Array renames D.Literals (1 .. D.Ends (D.Count));
          E : End_Array renames D.Ends (1 .. D.Count);
        begin
          D.Ends (D.Count) <= 12
          and then Valid (M'Last, L, E)
          and then Satisfies (L, E, M)
                   = (Holds (Output, M)
                      = Value (Op, Holds (A, M), Holds (B, M), Holds (C, M))));
end SMT.Gates;
