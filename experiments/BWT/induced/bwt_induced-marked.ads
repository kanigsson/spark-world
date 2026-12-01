with BWT_Induced.Factors;
with BWT_Induced.Number_Cycles;

private package BWT_Induced.Marked
  with SPARK_Mode, Ghost
is
   function Marked_Text (Text : Numbers) return Boolean
   is (Text'First = 1
       and then Text'Length in 1 .. BWT.Max_Length
       and then Text (1) = 0
       and then (for all P in 2 .. Text'Last => Text (P) > 0));

   procedure Single_Factor (Text : Numbers; Rows : BWT.Table)
   with
     Pre  =>
       Marked_Text (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Rows (1).Length = Text'Length,
     Post => Number_Cycles.Factorization (Text, Rows);

   procedure Marker_First (Text : Numbers; Rows : BWT.Table; SA : Numbers)
   with
     Pre  =>
       Marked_Text (Text) and then Number_Cycles.Ordered (Text, Rows, SA),
     Post => SA (1) = 1;
   procedure Finite_Order (Text : Numbers; Rows : BWT.Table; SA : Numbers)
   with
     Pre  =>
       Marked_Text (Text)
       and then Number_Cycles.Ordered (Text, Rows, SA)
       and then Rows (1).Length = Text'Length,
     Post =>
       (for all I in 2 .. SA'Last =>
          (for all J in I + 1 .. SA'Last => Finite_LE (Text, SA (I), SA (J))));
end BWT_Induced.Marked;
