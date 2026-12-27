with SAT.Proofs;
with SAT; use SAT;

package BMC
  with SPARK_Mode, Always_Terminates
is
   --  AIGER numbering. Signal 2 * I is node I, its successor is its
   --  complement. Node zero is the implicit constant False.
   Max_Cells : constant := 65_536;
   subtype Size is Natural range 0 .. Max_Cells - 1;
   subtype Signal is Natural range 0 .. 2 * Max_Cells - 1;
   type Reset is (Zero, One, Unknown);
   type Kind is (Input, Latch, Gate);
   type Node (What : Kind := Input) is record
      case What is
         when Input =>
            null;

         when Latch =>
            Next    : Signal;
            Initial : Reset := Zero;

         when Gate =>
            Left, Right : Signal;
      end case;
   end record;
   type Network is array (Positive range <>) of Node;
   type Circuit (Last : Size) is record
      Nodes : Network (1 .. Last);
      Bad   : Signal;
   end record;

   function Valid (S : Circuit) return Boolean
   is (S.Bad / 2 <= S.Last
       and then (for all I in S.Nodes'Range =>
                   (case S.Nodes (I).What is
                      when Input => True,
                      when Latch => S.Nodes (I).Next / 2 <= S.Last,
                      when Gate  =>
                        S.Nodes (I).Left / 2 < I
                        and S.Nodes (I).Right / 2 < I)));

   --  A trace contains every wire value, including the constant, in
   --  consecutive frames starting at time zero. Inputs are fresh each frame.
   subtype Cells is Positive range 1 .. Max_Cells;
   function Fits (S : Circuit; Bound : Natural) return Boolean
   is (Bound < Max_Cells / (S.Last + 1));
   function Length (S : Circuit; Depth : Natural) return Cells
   is ((Depth + 1) * (S.Last + 1))
   with
     Pre  => Fits (S, Depth),
     Post =>
       Length'Result > S.Last and then Length'Result mod (S.Last + 1) = 0;

   function Consistent (S : Circuit; T : Assignment; J : Cells) return Boolean
   with
     Pre =>
       Valid (S)
       and then T'First = 1
       and then J <= T'Last
       and then T'Last <= Max_Cells
       and then T'Last mod (S.Last + 1) = 0;

   function Counterexample (S : Circuit; T : Assignment) return Boolean
   with
     Pre =>
       Valid (S)
       and then T'First = 1
       and then T'Last in Cells
       and then T'Last mod (S.Last + 1) = 0;

   --  Completeness turns any violating execution into evidence for
   --  Reachable, including executions other than the solver's witness.
   function Reachable (S : Circuit; Depth : Natural) return Boolean
   with Ghost, Pre => Valid (S) and then Fits (S, Depth);
   procedure Completeness (S : Circuit; Depth : Natural; T : Assignment)
   with
     Ghost,
     Pre  =>
       Valid (S)
       and then Fits (S, Depth)
       and then T'First = 1
       and then T'Last = Length (S, Depth)
       and then Counterexample (S, T),
     Post => Reachable (S, Depth);

   --  A separate query at each depth. Validate rebuilds the formula
   --  from S so a producer can never replace the original premises.
   procedure Query
     (S : Circuit; D : Natural; L : out Literal_Array; E : out End_Array)
   with
     Pre  =>
       Valid (S)
       and then Fits (S, D)
       and then L'First = 1
       and then L'Last = 7 * Length (S, D) + 1
       and then E'First = 1
       and then E'Last = 3 * Length (S, D) + 1,
     Post => Valid (Length (S, D), L, E);

   procedure Validate
     (S        : Circuit;
      D        : Natural;
      Claim    : Verdict;
      T        : Assignment;
      Proof    : SAT.Proofs.Certificate;
      Accepted : out Boolean)
   with
     Pre  =>
       Valid (S)
       and then Fits (S, D)
       and then T'First = 1
       and then T'Last = Length (S, D),
     Post =>
       (if Accepted
        then
          (if Claim = Satisfiable
           then Counterexample (S, T)
           else not Reachable (S, D)));

   procedure Check
     (S     : Circuit;
      Bound : Natural;
      Found : out Boolean;
      Depth : out Natural;
      Trace : out Assignment)
   with
     Pre  =>
       Valid (S)
       and then Fits (S, Bound)
       and then Trace'First = 1
       and then Trace'Last = Length (S, Bound),
     Post =>
       Depth <= Bound
       and then (if Found
                 then Counterexample (S, Trace (1 .. Length (S, Depth)))
                 else Depth = Bound)
       and then (for all D in 0 .. Bound =>
                   (if not Found or D < Depth then not Reachable (S, D)));
end BMC;
