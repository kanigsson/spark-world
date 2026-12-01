--  Counts and ordinals of retained positions, independent of their names.

private package BWT_Induced.Selection
  with SPARK_Mode, Ghost
is
   function Supported (Marks : Numbers) return Boolean
   is (Marks'First = 1 and then Marks'Length <= BWT.Max_Length);

   function Count (Marks : Numbers; Through : Natural) return Natural
   is (if Through = 0
       then 0
       else Count (Marks, Through - 1) + Boolean'Pos (Marks (Through) > 0))
   with
     Pre                => Supported (Marks) and then Through <= Marks'Length,
     Post               => Count'Result <= Through,
     Subprogram_Variant => (Decreases => Through);

   procedure Monotone (Marks : Numbers; Low, High : Natural)
   with
     Pre                =>
       Supported (Marks) and then Low <= High and then High <= Marks'Length,
     Post               => Count (Marks, Low) <= Count (Marks, High),
     Subprogram_Variant => (Decreases => High);

   procedure Unmarked_Interval (Marks : Numbers; Low, High : Natural)
   with
     Pre                =>
       Supported (Marks)
       and then Low <= High
       and then High <= Marks'Length
       and then (for all P in Low + 1 .. High => Marks (P) = 0),
     Post               => Count (Marks, Low) = Count (Marks, High),
     Subprogram_Variant => (Decreases => High);

   procedure Selected_Order (Marks : Numbers; P : Natural; Q : Positive)
   with
     Pre  =>
       Supported (Marks)
       and then P < Q
       and then Q <= Marks'Length
       and then Marks (Q) > 0,
     Post => Count (Marks, P) < Count (Marks, Q);

   procedure Same_Count (Left, Right : Numbers; Through : Natural)
   with
     Pre                =>
       Supported (Left)
       and then Supported (Right)
       and then Left'Length = Right'Length
       and then Through <= Left'Length
       and then (for all P in 1 .. Through =>
                   (Left (P) > 0) = (Right (P) > 0)),
     Post               => Count (Left, Through) = Count (Right, Through),
     Subprogram_Variant => (Decreases => Through);

   procedure Marked (Before, After : Numbers; P : Positive; Through : Natural)
   with
     Pre                =>
       Supported (Before)
       and then Supported (After)
       and then Before'Length = After'Length
       and then Through <= Before'Length
       and then P in Before'Range
       and then Before (P) = 0
       and then After (P) > 0
       and then (for all Q in Before'Range =>
                   (if Q /= P then (Before (Q) > 0) = (After (Q) > 0))),
     Post               =>
       Count (After, Through)
       = Count (Before, Through) + Boolean'Pos (P <= Through),
     Subprogram_Variant => (Decreases => Through);

   --  A compacted prefix is a bijection with all marked positions.
   procedure Prefix_Count (SA, Marks : Numbers; M : Natural)
   with
     Pre  =>
       Supported (Marks)
       and then SA'First = 1
       and then SA'Length = Marks'Length
       and then M <= SA'Length
       and then (for all I in 1 .. M =>
                   SA (I) in Marks'Range and then Marks (SA (I)) > 0)
       and then (for all I in 1 .. M =>
                   (for all J in I + 1 .. M => SA (I) /= SA (J)))
       and then (for all P in Marks'Range =>
                   (if Marks (P) > 0
                    then (for some I in 1 .. M => SA (I) = P))),
     Post => Count (Marks, Marks'Length) = M;
   procedure Ordered_Ordinals (Map, Marks : Numbers)
   with
     Pre  =>
       Supported (Marks)
       and then Map'First = 1
       and then Map'Length <= Marks'Length
       and then (for all I in Map'Range =>
                   Map (I) in Marks'Range and then Count (Marks, Map (I)) = I),
     Post =>
       (for all I in Map'Range =>
          (for all J in I + 1 .. Map'Last => Map (I) < Map (J)));

   procedure Reordered (SA, Marks, Order, Map : Numbers)
   with
     Pre  =>
       Supported (Marks)
       and then SA'First = 1
       and then SA'Length = Marks'Length
       and then Permutation (Order)
       and then Map'First = 1
       and then Map'Length = Order'Length
       and then Map'Length <= Marks'Length
       and then (for all I in Map'Range =>
                   Map (I) in Marks'Range
                   and then Marks (Map (I)) > 0
                   and then Count (Marks, Map (I)) = I)
       and then (for all P in Marks'Range =>
                   (if Marks (P) > 0
                    then
                      Count (Marks, P) in Map'Range
                      and then Map (Count (Marks, P)) = P))
       and then (for all I in Order'Range => SA (I) = Map (Order (I))),
     Post =>
       (for all I in Order'Range =>
          SA (I) in Marks'Range and then Marks (SA (I)) > 0)
       and then (for all I in Order'Range =>
                   (for all J in I + 1 .. Order'Last => SA (I) /= SA (J)))
       and then (for all P in Marks'Range =>
                   (if Marks (P) > 0
                    then (for some I in Order'Range => SA (I) = P)));
end BWT_Induced.Selection;
