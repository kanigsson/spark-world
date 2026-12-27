generic
package Sequence_Diffs.Distances.Correspondence.Bands with SPARK_Mode, Pure is
   --  Diagonal K = J - I. The bounds are minus the deletion count
   --  and the insertion count returned by Shortest_Scripts.Probe.
   Max_Distance : constant := 2**14 - 2;
   subtype Depth is Natural range 0 .. Max_Distance;
   subtype Diagonal is Integer range -Max_Distance .. Max_Distance;
   type Cell is private;
   type Band is array (Count range <>, Diagonal range <>) of Cell;

   function Get (Map : Band; X : Positive; J : Count) return Crossing
   with
     Global => null,
     Pre    => X in Map'Range (1),
     Post   =>
       (if J - X not in Map'Range (2) then Get'Result = (False, False));

   procedure Analyze_Band (A, B : Sequence; Map : out Band)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       (Static =>
          In_Range (A, B)
          and then Map'First (1) = 0
          and then Map'Last (1) = A'Length
          and then 0 in Map'Range (2)
          and then Map'Length (2) <= Max_Distance + 1
          and then A'Length + Map'First (2) = B'Length - Map'Last (2)
          and then Map'Length (2) - 1
                   = Optimum (A, B, A'Length, B'Length, Insert_Delete)),
     Post   =>
       (for all X in 1 .. A'Length =>
          (for all J in 0 .. B'Length =>
             Exact (A, B, X, J, Map'Length (2) - 1, Get (Map, X, J))));
private
   type Score is range 0 .. Max_Distance + 1 with Size => 14;
   type Cell is record
      Prefix : Score;
      Flags  : Crossing;
   end record
   with Pack, Size => 16;
end Sequence_Diffs.Distances.Correspondence.Bands;
