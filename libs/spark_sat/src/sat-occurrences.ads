private package SAT.Occurrences
  with SPARK_Mode, Always_Terminates
is
   type Table (Variables, Total : Natural) is limited private
   with Default_Initial_Condition;
   function First (T : Table; L : Literal) return Positive
   with Pre => T.Total <= Max_Literals, Post => First'Result <= T.Total + 1;
   function Last (T : Table; L : Literal) return Natural
   with Pre => T.Total <= Max_Literals, Post => Last'Result <= T.Total;
   function Clause_Id (T : Table; K : Positive) return Positive
   with Pre => K <= T.Total;

   function Lookup (T : Table; L : Literal; C : Positive) return Natural
   with
     Ghost,
     Pre  => T.Total <= Max_Literals,
     Post =>
       (if Lookup'Result = 0
        then
          (for all K in First (T, L) .. Last (T, L) => Clause_Id (T, K) /= C)
        else
          Lookup'Result in First (T, L) .. Last (T, L)
          and then Clause_Id (T, Lookup'Result) = C);

   --  Every occurrence of L is in the indicated range. The range can
   --  include other literals in the same bucket.
   function Indexed
     (T : Table; Literals : Literal_Array; Ends : End_Array) return Boolean
   is (Valid (T.Variables, Literals, Ends)
       and then Literals'Last = T.Total
       and then (for all K in 1 .. T.Total => Clause_Id (T, K) in Ends'Range)
       and then (for all C in Ends'Range =>
                   (for all I in Start (Ends, C) .. Ends (C) =>
                      Lookup (T, Literals (I), C)
                      in First (T, Literals (I)) .. Last (T, Literals (I))
                      and then Clause_Id (T, Lookup (T, Literals (I), C))
                               = C)))
   with Ghost;
   procedure Build (T : out Table; Literals : Literal_Array; Ends : End_Array)
   with
     Pre  => Valid (T.Variables, Literals, Ends) and Literals'Last = T.Total,
     Post => Indexed (T, Literals, Ends);
private
   subtype Offset is Natural range 0 .. Max_Literals;
   type Offsets is array (Positive range <>) of Offset;
   type Indices is array (Positive range <>) of Positive;
   type Table (Variables, Total : Natural) is limited record
      Bound : Offsets (1 .. Total) := [others => 0];
      Rows  : Indices (1 .. Total) := [others => 1];
   end record;
end SAT.Occurrences;
