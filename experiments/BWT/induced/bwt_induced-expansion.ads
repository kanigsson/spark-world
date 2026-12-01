with BWT_Induced.Cycles;
with BWT_Induced.Factors;
with BWT_Induced.Number_Cycles;

private generic
   type Symbol is (<>);
   type Symbols is array (Positive range <>) of Symbol;
   with package Model is new BWT_Induced.Cycles (Symbol, Symbols)with Ghost;
package BWT_Induced.Expansion with SPARK_Mode, Ghost is
   use type BWT.Rotation;

   function Mapped
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers) return Boolean
   is (Number_Cycles.Supported (D)
       and then Factors.Shape (E)
       and then E'Length = D'Length
       and then Pos'First = 1
       and then Pos'Length = D'Length
       and then (for all I in Pos'Range => Pos (I) in Text'Range)
       and then (for all I in 2 .. Pos'Last => Pos (I - 1) < Pos (I))
       and then (for all I in Pos'Range =>
                   (if E (I) > 0
                    then
                      Rows (Pos (I)).Offset = 0
                      and then (for all J in I .. E (I) =>
                                  Rows (Pos (J)).First = Pos (I)))))
   with
     Pre => Model.Supported (Text) and then Factors.Layout (Rows, Text'Length);

   function Span
     (Text : Symbols; Rows : BWT.Table; Pos : Numbers; I : Positive)
      return Positive
   is (if I < Pos'Last and then Rows (Pos (I + 1)).First = Rows (Pos (I)).First
       then Pos (I + 1) - Pos (I)
       else Rows (Pos (I)).Length - Rows (Pos (I)).Offset)
   with
     Pre =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Pos'First = 1
       and then I in Pos'Range
       and then (for all J in Pos'Range => Pos (J) in Text'Range)
       and then (for all J in 2 .. Pos'Last => Pos (J - 1) < Pos (J));

   function Forward (R : BWT.Rotation; K : Natural) return BWT.Rotation
   is ((R.First, R.Length, (R.Offset + K) mod R.Length))
   with
     Pre  =>
       R.Offset < R.Length
       and then R.Length <= BWT.Max_Length
       and then K <= 2 * BWT.Max_Length,
     Post =>
       Forward'Result.First = R.First
       and then Forward'Result.Length = R.Length
       and then Forward'Result.Offset < R.Length;

   function Next_Index (E : Numbers; I : Positive) return Positive
   is (if Factors.Rows_Of (E) (I).Offset + 1 = Factors.Rows_Of (E) (I).Length
       then Factors.Rows_Of (E) (I).First
       else I + 1)
   with
     Pre  => Factors.Shape (E) and then I in E'Range,
     Post => Next_Index'Result in E'Range;

   procedure Block_Step
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I : Positive)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Mapped (Text, Rows, D, E, Pos)
       and then I in D'Range,
     Post =>
       Span (Text, Rows, Pos, I)
       <= Rows (Pos (I)).Length - Rows (Pos (I)).Offset
       and then Forward (Rows (Pos (I)), Span (Text, Rows, Pos, I))
                = Rows (Pos (Next_Index (E, I)));
   function Equal_Blocks
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers) return Boolean
   is (for all I in D'Range =>
         (for all J in D'Range =>
            (if D (I) = D (J)
             then
               Span (Text, Rows, Pos, I) = Span (Text, Rows, Pos, J)
               and then (for all K in 0 .. Span (Text, Rows, Pos, I) - 1 =>
                           Model.Letter (Text, Rows (Pos (I)), K)
                           = Model.Letter (Text, Rows (Pos (J)), K)))))
   with
     Pre =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Mapped (Text, Rows, D, E, Pos);

   function Rank_Order
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers) return Boolean
   is (for all I in D'Range =>
         (for all J in D'Range =>
            (if D (I) < D (J)
             then
               not Model.LE
                     (Text, Rows (Pos (J)), Rows (Pos (I)), 2 * Text'Length))))
   with
     Pre =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Mapped (Text, Rows, D, E, Pos);

   function Compatible
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers) return Boolean
   is (Mapped (Text, Rows, D, E, Pos)
       and then Equal_Blocks (Text, Rows, D, E, Pos)
       and then Rank_Order (Text, Rows, D, E, Pos))
   with
     Pre => Model.Supported (Text) and then Factors.Layout (Rows, Text'Length);

   function Numeric_Index
     (E : Numbers; I : Positive; K : Natural) return Positive
   is (Factors.Rows_Of (E) (I).First
       + (Factors.Rows_Of (E) (I).Offset + K)
         mod Factors.Rows_Of (E) (I).Length)
   with
     Pre  =>
       Factors.Shape (E)
       and then I in E'Range
       and then K <= 2 * BWT.Max_Length,
     Post => Numeric_Index'Result in E'Range;

   procedure Compare
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers; I, J : Positive)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Compatible (Text, Rows, D, E, Pos)
       and then I in D'Range
       and then J in D'Range,
     Post =>
       Number_Cycles.LE
         (D, Factors.Rows_Of (E) (I), Factors.Rows_Of (E) (J), 2 * D'Length)
       = Model.LE (Text, Rows (Pos (I)), Rows (Pos (J)), 2 * Text'Length)
       and then Number_Cycles.Equal_Prefix
                  (D,
                   Factors.Rows_Of (E) (I),
                   Factors.Rows_Of (E) (J),
                   2 * D'Length)
                = Model.Equal_Prefix
                    (Text, Rows (Pos (I)), Rows (Pos (J)), 2 * Text'Length)
       and then Number_Cycles.Key_LE
                  (D, Factors.Rows_Of (E) (I), Factors.Rows_Of (E) (J))
                = Model.Key_LE (Text, Rows (Pos (I)), Rows (Pos (J)));

   procedure Reduced_Factors
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers)
   with
     Pre  =>
       Model.Supported (Text)
       and then Model.Factorization (Text, Rows)
       and then Compatible (Text, Rows, D, E, Pos),
     Post => Number_Cycles.Factorization (D, Factors.Rows_Of (E));

   procedure Compare_All
     (Text : Symbols; Rows : BWT.Table; D, E, Pos : Numbers)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then Compatible (Text, Rows, D, E, Pos),
     Post =>
       (for all I in D'Range =>
          (for all J in D'Range =>
             Number_Cycles.Key_LE
               (D, Factors.Rows_Of (E) (I), Factors.Rows_Of (E) (J))
             = Model.Key_LE (Text, Rows (Pos (I)), Rows (Pos (J)))));
end BWT_Induced.Expansion;
