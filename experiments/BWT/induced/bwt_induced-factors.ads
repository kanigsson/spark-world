with BWT.Bijective;

private package BWT_Induced.Factors
  with SPARK_Mode
is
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

   function Ends_Of (S : String) return Numbers
   with
     Inline,
     Pre  => BWT.Supported (S),
     Post =>
       Shape (Ends_Of'Result)
       and then Ends_Of'Result'Length = S'Length
       and then Matches (Ends_Of'Result, BWT.Bijective.Factor_Rotations (S));
end BWT_Induced.Factors;
