with BWT.Bijective;

private package BWT_Induced.Factors
  with SPARK_Mode
is
   use type BWT.Table;
   use type BWT.Rotation;

   function Shape (Ends : Numbers) return Boolean
   is (Ends'First = 1
       and then Ends'Length <= BWT.Max_Length
       and then (if Ends'Length > 0 then Ends (1) > 0)
       and then (for all P in Ends'Range =>
                   (if Ends (P) /= 0
                    then
                      Ends (P) in P .. Ends'Last
                      and then (for all Q in P + 1 .. Ends (P) => Ends (Q) = 0)
                      and then (if Ends (P) < Ends'Last
                                then Ends (Ends (P) + 1) > 0))))
   with Ghost;

   --  Closed factors precede First; the current factor and the unused tail
   --  still have zero ends. Closing the current factor advances First.
   function Open_Partition (Ends : Numbers; First : Positive) return Boolean
   is (Ends'First = 1
       and then Ends'Length <= BWT.Max_Length
       and then First <= Ends'Length + 1
       and then (if First > 1 then Ends (1) > 0)
       and then (for all P in 1 .. First - 1 =>
                   (if Ends (P) > 0
                    then
                      Ends (P) in P .. First - 1
                      and then (for all Q in P + 1 .. Ends (P) => Ends (Q) = 0)
                      and then (if Ends (P) < First - 1
                                then Ends (Ends (P) + 1) > 0)))
       and then (for all P in First .. Ends'Last => Ends (P) = 0))
   with Ghost;

   procedure Close_Partition (Before, After : Numbers; First, Last : Positive)
   with
     Ghost,
     Pre  =>
       Open_Partition (Before, First)
       and then First <= Last
       and then Last <= Before'Length
       and then After'First = 1
       and then After'Length = Before'Length
       and then (for all P in After'Range =>
                   After (P) = (if P = First then Last else Before (P))),
     Post =>
       Open_Partition (After, Last + 1)
       and then (if Last = After'Length then Shape (After));

   function Matches (Ends : Numbers; Rows : BWT.Table) return Boolean
   is (Ends'First = 1
       and then Ends'Length <= BWT.Max_Length
       and then Rows'First = 1
       and then Rows'Length = Ends'Length
       and then (for all P in Rows'Range => BWT.Valid (Rows (P), Rows'Length))
       and then (for all P in Ends'Range =>
                   Ends (P)
                   = (if Rows (P).Offset = 0
                      then P + Rows (P).Length - 1
                      else 0)))
   with Ghost;

   --  The alphabet-independent part of a factor table: each position names
   --  its containing cycle, and every position in that cycle agrees on it.
   function Layout (Rows : BWT.Table; N : Natural) return Boolean
   is (N <= BWT.Max_Length
       and then Rows'First = 1
       and then Rows'Length = N
       and then (for all P in Rows'Range =>
                   BWT.Valid (Rows (P), N)
                   and then Rows (P).First + Rows (P).Offset = P
                   and then (for all Q in
                               Rows (P).First
                               .. Rows (P).First + Rows (P).Length - 1 =>
                               Rows (Q).First = Rows (P).First
                               and then Rows (Q).Length = Rows (P).Length)))
   with Ghost;

   function Rows_Of (Ends : Numbers) return BWT.Table
   with
     Ghost,
     Pre  => Shape (Ends),
     Post =>
       Layout (Rows_Of'Result, Ends'Length)
       and then Matches (Ends, Rows_Of'Result);

   function Prev (Rows : BWT.Table; P : Positive) return Positive
   is (if Rows (P).Offset = 0 then P + Rows (P).Length - 1 else P - 1)
   with
     Ghost,
     Pre  => Layout (Rows, Rows'Length) and then P in Rows'Range,
     Post => Prev'Result in Rows'Range;

   function Next_Pos (Rows : BWT.Table; P : Positive) return Positive
   is (if Rows (P).Offset + 1 = Rows (P).Length then Rows (P).First else P + 1)
   with
     Ghost,
     Pre  => Layout (Rows, Rows'Length) and then P in Rows'Range,
     Post => Next_Pos'Result in Rows'Range;

   procedure Neighbors (Ends : Numbers; Rows : BWT.Table; P : Positive)
   with
     Ghost,
     Pre  =>
       Layout (Rows, Ends'Length)
       and then Matches (Ends, Rows)
       and then P in Rows'Range,
     Post =>
       Prev (Rows, P) in Rows'Range
       and then Next_Pos (Rows, P) in Rows'Range
       and then Prev (Rows, P) = (if Ends (P) > 0 then Ends (P) else P - 1)
       and then Rows (Prev (Rows, P)) = BWT.Previous (Rows (P))
       and then Rows (Next_Pos (Rows, P))
                = (Rows (P).First,
                   Rows (P).Length,
                   (if Rows (P).Offset + 1 = Rows (P).Length
                    then 0
                    else Rows (P).Offset + 1))
       and then Next_Pos (Rows, Prev (Rows, P)) = P
       and then Prev (Rows, Next_Pos (Rows, P)) = P;

   procedure Unique (Ends : Numbers; A, B : BWT.Table)
   with
     Ghost,
     Pre  =>
       Layout (A, Ends'Length)
       and then Layout (B, Ends'Length)
       and then Matches (Ends, A)
       and then Matches (Ends, B),
     Post => A = B;

   function Ends_Of (S : String) return Numbers
   with
     Inline,
     Pre  => BWT.Supported (S),
     Post =>
       Shape (Ends_Of'Result)
       and then Ends_Of'Result'Length = S'Length
       and then Matches (Ends_Of'Result, BWT.Bijective.Factor_Rotations (S));
end BWT_Induced.Factors;
