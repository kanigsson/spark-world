with BWT.Ranks;

--  Rotation tables sorted by prefix doubling. Each round ranks the rows by
--  twice as many letters as the last, from pairs of the last round's ranks.
--  The result meets the hypotheses of Classical_Rows_Unique and
--  Bijective_Rows_Unique, so it is the specified table without reference to
--  how that one is sorted.

package BWT.Doubling
  with SPARK_Mode
is
   --  Row P is the rotation, starting at P, of the factor that contains P.
   --  The classical table sorts such rows for a single factor, the
   --  bijective one for the Lyndon factors.
   function Cycles (S : String; Factors : Table) return Boolean
   is (Factors'First = 1
       and then Factors'Length = S'Length
       and then (for all P in Factors'Range =>
                   Valid (Factors (P), S'Length)
                   and then Factors (P).First + Factors (P).Offset = P
                   and then (for all Q in
                               Factors (P).First
                               .. Factors (P).First + Factors (P).Length - 1 =>
                               Factors (Q).First = Factors (P).First
                               and then Factors (Q).Length
                                        = Factors (P).Length)))
   with Ghost, Pre => Supported (S);

   --  Materialize rows only for callers that need the full table. Encoders
   --  use this as a ghost view of their sorted positions.
   function Rows_Of (Factors : Table; Order : Ranks.Mapping) return Table
   with
     Pre  =>
       Factors'First = 1
       and then Factors'Length <= Max_Length
       and then Order'First = 1
       and then Order'Length = Factors'Length
       and then (for all P of Order => P in Factors'Range),
     Post =>
       Rows_Of'Result'First = 1
       and then Rows_Of'Result'Last = Factors'Last
       and then Rows_Of'Result'Length = Factors'Length
       and then (for all I in Order'Range =>
                   Rows_Of'Result (I) = Factors (Order (I)));

   --  An empty descriptor table represents rotations of the whole string.
   function Expanded (S : String; Factors : Table) return Table
   is (if Factors'Length = 0 and then S'Length > 0
       then Rotations_Of (S)
       else Factors)
   with Ghost, Pre => Supported (S);

   procedure Sort_Positions
     (S : String; Factors : Table; Ties : Tie_Order; Order : out Ranks.Mapping)
   with
     Pre  =>
       Supported (S)
       and then Cycles (S, Expanded (S, Factors))
       and then Order'First = 1
       and then Order'Length = S'Length,
     Post =>
       Order'Length = S'Length
       and then Ranks.Permutation (Order)
       and then Well_Formed (S, Rows_Of (Expanded (S, Factors), Order))
       and then Distinct (Rows_Of (Expanded (S, Factors), Order))
       and then Same_Rows
                  (Rows_Of (Expanded (S, Factors), Order),
                   Expanded (S, Factors))
       and then Sorted (S, Rows_Of (Expanded (S, Factors), Order), Ties);

   function Sorted_Positions
     (S : String; Factors : Table; Ties : Tie_Order) return Ranks.Mapping
   with
     Pre  => Supported (S) and then Cycles (S, Factors),
     Post =>
       Sorted_Positions'Result'Length = S'Length
       and then Ranks.Permutation (Sorted_Positions'Result)
       and then Well_Formed (S, Rows_Of (Factors, Sorted_Positions'Result))
       and then Distinct (Rows_Of (Factors, Sorted_Positions'Result))
       and then Same_Rows (Rows_Of (Factors, Sorted_Positions'Result), Factors)
       and then Sorted (S, Rows_Of (Factors, Sorted_Positions'Result), Ties);

   function Sorted_Rows
     (S : String; Factors : Table; Ties : Tie_Order) return Table
   with
     Pre  => Supported (S) and then Cycles (S, Factors),
     Post =>
       Well_Formed (S, Sorted_Rows'Result)
       and then Distinct (Sorted_Rows'Result)
       and then Same_Rows (Sorted_Rows'Result, Factors)
       and then Sorted (S, Sorted_Rows'Result, Ties);
end BWT.Doubling;
