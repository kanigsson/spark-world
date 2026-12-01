with BWT_Induced.Factors;

private package BWT_Induced.Path_Lengths
  with Ghost, SPARK_Mode
is
   function Last (R : BWT.Rotation) return Positive
   is (R.First + (R.Length - 1))
   with Pre => R.First <= BWT.Max_Length and then R.Length <= BWT.Max_Length;

   -- Length excludes the following mark. At a factor end the next row is
   -- its start; the end contributes the last symbol before that wrap.
   function Distance
     (Rows : BWT.Table; Marks : Numbers; P : Positive) return Natural
   with
     Pre                =>
       Factors.Layout (Rows, Marks'Length)
       and then Marks'First = 1
       and then P in Marks'Range,
     Post               =>
       (if Rows (P).Length = 1
        then Distance'Result = 0
        else
          Distance'Result in 1 .. Rows (P).Length - Rows (P).Offset
          and then (for all Q in P + 1 .. P + Distance'Result - 1 =>
                      Marks (Q) = 0)
          and then (if P + Distance'Result <= Last (Rows (P))
                    then Marks (P + Distance'Result) > 0)),
     Subprogram_Variant => (Decreases => Marks'Last - P);

   procedure Step (Rows : BWT.Table; Marks : Numbers; P : Positive)
   with
     Pre  =>
       Factors.Layout (Rows, Marks'Length)
       and then Marks'First = 1
       and then P in Marks'Range
       and then Rows (P).Length > 1,
     Post =>
       Distance (Rows, Marks, P)
       = (if P = Last (Rows (P)) or else Marks (P + 1) > 0
          then 1
          else Distance (Rows, Marks, P + 1) + 1);

   procedure At_Mark (Rows : BWT.Table; Marks : Numbers; P : Positive)
   with
     Pre  =>
       Factors.Layout (Rows, Marks'Length)
       and then Marks'First = 1
       and then P in Marks'Range
       and then Rows (P).Length > 1
       and then Marks (P) in 1 .. Rows (P).Length - Rows (P).Offset
       and then (for all Q in P + 1 .. P + Marks (P) - 1 => Marks (Q) = 0)
       and then (if P + Marks (P) <= Last (Rows (P))
                 then Marks (P + Marks (P)) > 0),
     Post => Marks (P) = Distance (Rows, Marks, P);
end BWT_Induced.Path_Lengths;
