package body Sequence_Diffs.Distances.Correspondence
  with SPARK_Mode
is
   procedure Suffix_Row (A, B : Sequence; X : Count; Row : out Costs)
   with
     Pre  =>
       In_Range (A, B)
       and then X <= A'Length
       and then Row'First = 0
       and then Row'Last = B'Length,
     Post => (for all J in Row'Range => Row (J) = Remaining (A, B, X, J))
   is
      Diagonal, Below : Natural;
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
      end loop;
   end Suffix_Row;

   procedure Analyze
     (A, B     : Sequence;
      X        : Positive;
      At_Cut   : out Choices;
      Distance : out Natural)
   is
      Prefix, Suffix : Costs (0 .. B'Length);
      Best           : Count := 0
      with Ghost;
      Retain         : Boolean := False
      with Ghost;
   begin
      Prefix_Row (A, B, X - 1, Insert_Delete, Prefix);
      Suffix_Row (A, B, X, Suffix);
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
         At_Cut (J).Delete := Prefix (J) + 1 + Suffix (J) = Distance;
         if Eligible (A, B, X, J, True) then
            At_Cut (J).Keep := Prefix (J - 1) + Suffix (J) = Distance;
         else
            At_Cut (J).Keep := False;
         end if;
         pragma
           Loop_Invariant
             (if Best <= J then At_Cut (Best).Delete or At_Cut (Best).Keep);
         pragma
           Loop_Invariant
             (for all K in 0 .. J =>
                At_Cut (K).Delete = (Distance = Through (A, B, X, K, False))
                and then (if Eligible (A, B, X, K, True)
                          then
                            At_Cut (K).Keep
                            = (Distance = Through (A, B, X, K, True))
                          else not At_Cut (K).Keep));
      end loop;
   end Analyze;

   function Classify (At_Cut : Choices) return Classification is
      Can_Delete, Seen, Multiple : Boolean := False;
   begin
      for J in At_Cut'Range loop
         Can_Delete := Can_Delete or At_Cut (J).Delete;
         Multiple := Multiple or (Seen and At_Cut (J).Keep);
         Seen := Seen or At_Cut (J).Keep;
         pragma
           Loop_Invariant
             (Can_Delete = (for some K in 0 .. J => At_Cut (K).Delete));
         pragma
           Loop_Invariant (Seen = (for some K in 0 .. J => At_Cut (K).Keep));
         pragma
           Loop_Invariant
             (Multiple
                = (for some K in 0 .. J =>
                     At_Cut (K).Keep
                     and then (for some L in 0 .. K - 1 => At_Cut (L).Keep)));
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
