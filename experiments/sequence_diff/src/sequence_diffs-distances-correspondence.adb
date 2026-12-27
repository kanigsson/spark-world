with Ada.Unchecked_Deallocation;

package body Sequence_Diffs.Distances.Correspondence
  with SPARK_Mode
is
   procedure Retreat (A, B : Sequence; I : Count; Row : in out Costs)
   with
     Pre  =>
       In_Range (A, B)
       and then I < A'Length
       and then Row'First = 0
       and then Row'Last = B'Length
       and then (for all J in Row'Range =>
                   Row (J) = Remaining (A, B, I + 1, J)),
     Post => (for all J in Row'Range => Row (J) = Remaining (A, B, I, J))
   is
      Diagonal, Below : Natural;
   begin
      Diagonal := Row (B'Length);
      Row (B'Length) := A'Length - I;
      for J in reverse 0 .. B'Length - 1 loop
         pragma Loop_Invariant (Diagonal = Remaining (A, B, I + 1, J + 1));
         pragma
           Loop_Invariant
             (for all K in J + 1 .. B'Length =>
                Row (K) = Remaining (A, B, I, K));
         pragma
           Loop_Invariant
             (for all K in 0 .. J => Row (K) = Remaining (A, B, I + 1, K));
         Below := Row (J);
         Row (J) :=
           Natural'Min
             (1 + Natural'Min (Below, Row (J + 1)),
              Diagonal
              + Diagonal_Cost
                  (A (A'First + I), B (B'First + J), Insert_Delete));
         Diagonal := Below;
      end loop;
   end Retreat;

   procedure Suffix_Row (A, B : Sequence; X : Count; Row : out Costs)
   with
     Pre  =>
       In_Range (A, B)
       and then X <= A'Length
       and then Row'First = 0
       and then Row'Last = B'Length,
     Post => (for all J in Row'Range => Row (J) = Remaining (A, B, X, J))
   is
   begin
      Row := [others => 0];
      for J in Row'Range loop
         Row (J) := B'Length - J;
         pragma
           Loop_Invariant
             (for all K in 0 .. J => Row (K) = Remaining (A, B, A'Length, K));
      end loop;
      for I in reverse X .. A'Length - 1 loop
         pragma
           Loop_Invariant
             (for all K in Row'Range => Row (K) = Remaining (A, B, I + 1, K));
         Retreat (A, B, I, Row);
      end loop;
   end Suffix_Row;

   --  Compare both ways of consuming X at target column J. At zero
   --  only deletion is legal and the left-hand score is unused.
   function Flags
     (A, B : Sequence; X, J : Count; Left, Current, Suffix, Distance : Natural)
      return Crossing
   with
     Pre  =>
       (Static =>
          Eligible (A, B, X, J, False)
          and then Current = Optimum (A, B, X - 1, J, Insert_Delete)
          and then (if J > 0
                    then Left = Optimum (A, B, X - 1, J - 1, Insert_Delete))
          and then Suffix = Remaining (A, B, X, J)),
     Post => Exact (A, B, X, J, Distance, Flags'Result)
   is
   begin
      return
        (Delete => Current + 1 + Suffix = Distance,
         Keep   =>
           Eligible (A, B, X, J, True) and then Left + Suffix = Distance);
   end Flags;

   procedure Analyze
     (A, B     : Sequence;
      X        : Positive;
      At_Cut   : out Choices;
      Distance : out Natural)
   is
      type Cost_Ref is access Costs;
      procedure Free is new Ada.Unchecked_Deallocation (Costs, Cost_Ref);
      Prefix, Suffix : Cost_Ref := new Costs'(0 .. B'Length => 0);
      Best           : Count := 0
      with Ghost;
      Retain         : Boolean := False
      with Ghost;
   begin
      Prefix_Row (A, B, X - 1, Insert_Delete, Prefix.all);
      Suffix_Row (A, B, X, Suffix.all);
      Distance := Prefix (0) + 1 + Suffix (0);
      for J in 1 .. B'Length loop
         if Prefix (J) + 1 + Suffix (J) < Distance then
            Distance := Prefix (J) + 1 + Suffix (J);
            Best := J;
            Retain := False;
         end if;
         if Eligible (A, B, X, J, True)
           and then Prefix (J - 1) + Suffix (J) < Distance
         then
            Distance := Prefix (J - 1) + Suffix (J);
            Best := J;
            Retain := True;
         end if;
         pragma
           Loop_Invariant
             (Best <= J
                and then Eligible (A, B, X, Best, Retain)
                and then Distance = Through (A, B, X, Best, Retain));
         pragma
           Loop_Invariant
             (for all K in 0 .. J =>
                Distance <= Through (A, B, X, K, False)
                and then (if Eligible (A, B, X, K, True)
                          then Distance <= Through (A, B, X, K, True)));
      end loop;

      At_Cut := [others => (False, False)];
      for J in At_Cut'Range loop
         At_Cut (J) :=
           Flags
             (A,
              B,
              X,
              J,
              (if J = 0 then 0 else Prefix (J - 1)),
              Prefix (J),
              Suffix (J),
              Distance);
         pragma
           Loop_Invariant
             (if Best <= J then At_Cut (Best).Delete or At_Cut (Best).Keep);
         pragma
           Loop_Invariant
             (for all K in 0 .. J => Exact (A, B, X, K, Distance, At_Cut (K)));
      end loop;
      Free (Prefix);
      Free (Suffix);
   end Analyze;

   --  While filling the grid the two bits store a horizontal score
   --  difference. Column zero is implicit: its cost is X - 1.
   function Change (C : Crossing) return Integer
   is (Boolean'Pos (C.Keep) - Boolean'Pos (C.Delete));

   function Saved (A, B : Sequence; X, J : Count; C : Crossing) return Boolean
   is (Optimum (A, B, X - 1, J - 1, Insert_Delete) + Change (C)
       = Optimum (A, B, X - 1, J, Insert_Delete))
   with
     Ghost,
     Pre =>
       In_Range (A, B) and then X in 1 .. A'Length and then J in 1 .. B'Length;

   procedure Analyze_All
     (A, B : Sequence; Map : out Table; Distance : out Natural)
   is
      pragma
        Annotate (GNATprove, Hide_Info, "Expression_Function_Body", Exact);
      type Cost_Ref is access Costs;
      procedure Free is new Ada.Unchecked_Deallocation (Costs, Cost_Ref);
      Row           : Cost_Ref := new Costs'(0 .. B'Length => 0);
      Left, Current : Natural;
   begin
      Map := [others => [others => (False, False)]];
      Prefix_Row (A, B, 0, Insert_Delete, Row.all);
      for X in Map'Range (1) loop
         pragma Loop_Invariant (Smooth (Row.all));
         pragma
           Loop_Invariant
             (for all J in Row'Range =>
                Row (J) = Optimum (A, B, X - 1, J, Insert_Delete));
         pragma
           Loop_Invariant
             (for all I in 1 .. X - 1 =>
                (for all J in 1 .. B'Length =>
                   Saved (A, B, I, J, Map (I, J))));
         for J in 1 .. B'Length loop
            Map (X, J) :=
              (Delete => Row (J) < Row (J - 1), Keep => Row (J) > Row (J - 1));
            pragma
              Loop_Invariant
                (for all K in 1 .. J => Saved (A, B, X, K, Map (X, K)));
         end loop;
         Advance (A, B, X, Insert_Delete, Row.all);
      end loop;
      Distance := Row (B'Length);

      --  Walk the suffix grid in reverse source order. Within a row
      --  recover successive prefix costs before overwriting each pair
      --  of bits with its final flags.
      Suffix_Row (A, B, A'Length, Row.all);
      for X in reverse Map'Range (1) loop
         pragma
           Loop_Invariant
             (for all J in Row'Range => Row (J) = Remaining (A, B, X, J));
         pragma
           Loop_Invariant
             (for all I in 1 .. X =>
                (for all J in 1 .. B'Length =>
                   Saved (A, B, I, J, Map (I, J))));
         pragma
           Loop_Invariant
             (for all I in X + 1 .. A'Length =>
                (for all J in Row'Range =>
                   Exact (A, B, I, J, Distance, Map (I, J))));
         Left := X - 1;
         Map (X, 0) := Flags (A, B, X, 0, 0, Left, Row (0), Distance);
         for J in 1 .. B'Length loop
            pragma
              Loop_Invariant
                (Left = Optimum (A, B, X - 1, J - 1, Insert_Delete));
            pragma
              Loop_Invariant
                (for all K in J .. B'Length => Saved (A, B, X, K, Map (X, K)));
            pragma
              Loop_Invariant
                (for all K in 0 .. J - 1 =>
                   Exact (A, B, X, K, Distance, Map (X, K)));
            Current := Left + Change (Map (X, J));
            Map (X, J) := Flags (A, B, X, J, Left, Current, Row (J), Distance);
            Left := Current;
         end loop;
         pragma
           Assert
             (for all K in Row'Range =>
                Exact (A, B, X, K, Distance, Map (X, K)));
         if X > 1 then
            Retreat (A, B, X - 1, Row.all);
         end if;
      end loop;
      Free (Row);
   end Analyze_All;

   procedure Read_Row (Map : Table; X : Positive; At_Cut : out Choices) is
   begin
      At_Cut := [others => (False, False)];
      for J in At_Cut'Range loop
         At_Cut (J) := Map (X, J);
         pragma
           Loop_Invariant
             (for all K in At_Cut'First .. J => At_Cut (K) = Map (X, K));
      end loop;
   end Read_Row;

   function Classify (At_Cut : Choices) return Classification is
      Can_Delete, Seen, Multiple : Boolean := False;
   begin
      for J in At_Cut'Range loop
         Can_Delete := Can_Delete or At_Cut (J).Delete;
         Multiple := Multiple or (Seen and At_Cut (J).Keep);
         Seen := Seen or At_Cut (J).Keep;
         pragma
           Loop_Invariant
             (Can_Delete
                = (for some K in At_Cut'First .. J => At_Cut (K).Delete));
         pragma
           Loop_Invariant
             (Seen = (for some K in At_Cut'First .. J => At_Cut (K).Keep));
         pragma
           Loop_Invariant
             (Multiple
                = (for some K in At_Cut'First .. J =>
                     At_Cut (K).Keep
                     and then (for some L in At_Cut'First .. K - 1 =>
                                 At_Cut (L).Keep)));
      end loop;
      return
        (if not Seen
         then Deleted
         elsif Can_Delete
         then Optional
         elsif Multiple
         then Ambiguous
         else Forced);
   end Classify;
end Sequence_Diffs.Distances.Correspondence;
