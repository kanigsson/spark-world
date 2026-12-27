generic
package Sequence_Diffs.Distances.Correspondence with SPARK_Mode, Pure is
   --  One cut through the edit grid. At column J a path can delete
   --  source element X after J outputs or keep it as output J.
   type Crossing is record
      Delete, Keep : Boolean;
   end record
   with Pack;
   type Choices is array (Count range <>) of Crossing;
   type Classification is (Forced, Ambiguous, Optional, Deleted);

   --  Mirror of Optimum, peeling the first edit of the remaining suffix.
   function Remaining (A, B : Sequence; I, J : Count) return Natural
   is (if I = A'Length
       then B'Length - J
       elsif J = B'Length
       then A'Length - I
       else
         Natural'Min
           (1
            + Natural'Min
                (Remaining (A, B, I + 1, J), Remaining (A, B, I, J + 1)),
            Diagonal_Cost (A (A'First + I), B (B'First + J), Insert_Delete)
            + Remaining (A, B, I + 1, J + 1)))
   with
     Ghost,
     Pre                =>
       In_Range (A, B) and then I <= A'Length and then J <= B'Length,
     Post               => Remaining'Result <= (A'Length - I) + (B'Length - J),
     Subprogram_Variant => (Increases => I + J);

   function Eligible
     (A, B : Sequence; X, J : Count; Keep : Boolean) return Boolean
   is (In_Range (A, B)
       and then X in 1 .. A'Length
       and then J <= B'Length
       and then (if Keep
                 then
                   J > 0
                   and then A (A'First + (X - 1)) = B (B'First + (J - 1))));

   function Through
     (A, B : Sequence; X, J : Count; Keep : Boolean) return Natural
   is (Optimum (A, B, X - 1, (if Keep then J - 1 else J), Insert_Delete)
       + Boolean'Pos (not Keep)
       + Remaining (A, B, X, J))
   with
     Ghost,
     Pre  => Eligible (A, B, X, J, Keep),
     Post => Through'Result <= A'Length + B'Length;

   function Exact
     (A, B : Sequence; X, J : Count; Distance : Natural; C : Crossing)
      return Boolean
   is (C.Delete = (Distance = Through (A, B, X, J, False))
       and then (if Eligible (A, B, X, J, True)
                 then C.Keep = (Distance = Through (A, B, X, J, True))
                 else not C.Keep))
   with Ghost, Pre => Eligible (A, B, X, J, False);

   --  The minimum is attained. Both flags are exact, including ties.
   procedure Analyze
     (A, B     : Sequence;
      X        : Positive;
      At_Cut   : out Choices;
      Distance : out Natural)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then X <= A'Length
       and then At_Cut'First = 0
       and then At_Cut'Last = B'Length,
     Post   =>
       Distance <= A'Length + B'Length
       and then (for some C of At_Cut => C.Delete or C.Keep)
       and then (for all J in At_Cut'Range =>
                   Distance <= Through (A, B, X, J, False)
                   and then (if Eligible (A, B, X, J, True)
                             then Distance <= Through (A, B, X, J, True))
                   and then Exact (A, B, X, J, Distance, At_Cut (J)));

   --  One packed row per source offset, including column zero for
   --  deletion before any output. Both dimensions may be large.
   type Table is array (Positive range <>, Count range <>) of Crossing
   with Pack;

   procedure Analyze_All
     (A, B : Sequence; Map : out Table; Distance : out Natural)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       In_Range (A, B)
       and then Map'First (1) = 1
       and then Map'Last (1) = A'Length
       and then Map'First (2) = 0
       and then Map'Last (2) = B'Length,
     Post   =>
       Distance = Optimum (A, B, A'Length, B'Length, Insert_Delete)
       and then (for all X in Map'Range (1) =>
                   (for all J in Map'Range (2) =>
                      Exact (A, B, X, J, Distance, Map (X, J))));

   procedure Read_Row (Map : Table; X : Positive; At_Cut : out Choices)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       X in Map'Range (1)
       and then At_Cut'First = Map'First (2)
       and then At_Cut'Last = Map'Last (2),
     Post   => (for all J in At_Cut'Range => At_Cut (J) = Map (X, J));

   function Classify (At_Cut : Choices) return Classification
   with
     Global => null,
     Pre    =>
       At_Cut'First = 0
       and then 0 in At_Cut'Range
       and then not At_Cut (0).Keep
       and then (for some C of At_Cut => C.Delete or C.Keep),
     Post   =>
       (Classify'Result in Deleted | Optional)
       = (for some C of At_Cut => C.Delete)
       and then (Classify'Result = Deleted)
                = (for all C of At_Cut => not C.Keep)
       and then (if Classify'Result in Forced | Ambiguous
                 then
                   (Classify'Result = Ambiguous)
                   = (for some J in At_Cut'Range =>
                        At_Cut (J).Keep
                        and then (for some K in 0 .. J - 1 =>
                                    At_Cut (K).Keep)));
end Sequence_Diffs.Distances.Correspondence;
