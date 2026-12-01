with BWT_Induced.Cycles;
with BWT_Induced.Number_Cycles;
with BWT_Induced.Factors;
with BWT_Induced.Packing;

private generic
   type Symbol is (<>);
   type Symbols is array (Positive range <>) of Symbol;
   with package Model is new BWT_Induced.Cycles (Symbol, Symbols)with Ghost;
package BWT_Induced.Restoration with SPARK_Mode is
   function Seed_List
     (Text : Symbols; SA, Marks : Numbers; M : Natural) return Boolean
   is (Model.Supported (Text)
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then Marks'First = 1
       and then Marks'Length = Text'Length
       and then M <= SA'Length
       and then (for all I in 1 .. M =>
                   SA (I) in Text'Range and then Marks (SA (I)) > 0)
       and then (for all I in 1 .. M =>
                   (for all J in 1 .. M => (if I /= J then SA (I) /= SA (J))))
       and then (for all P in Marks'Range =>
                   (if Marks (P) > 0
                    then (for some I in 1 .. M => SA (I) = P))))
   with Ghost;

   function In_Order
     (Text : Symbols; Rows : BWT.Table; SA : Numbers; M : Natural)
      return Boolean
   is (for all I in 1 .. M =>
         (for all J in I .. M =>
            Model.Key_LE (Text, Rows (SA (I)), Rows (SA (J)))))
   with
     Ghost,
     Pre =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then SA'First = 1
       and then M <= SA'Length
       and then (for all I in 1 .. M => SA (I) in Text'Range);

   procedure Unique_Names
     (Text : Symbols; Rows : BWT.Table; SA, Names : Numbers; M : Natural)
   with
     Ghost,
     Pre  =>
       Seed_List (Text, SA, Names, M)
       and then Factors.Layout (Rows, Text'Length)
       and then (for all I in 1 .. M => Names (SA (I)) = I)
       and then (for all I in 1 .. M =>
                   (for all J in 1 .. M =>
                      (if Names (SA (I)) < Names (SA (J))
                       then
                         not Model.LE
                               (Text,
                                Rows (SA (J)),
                                Rows (SA (I)),
                                2 * Text'Length)))),
     Post => In_Order (Text, Rows, SA, M);

   procedure Lift
     (Text                          : Symbols;
      Ends, D, E, Pos, Order, Names : Numbers;
      SA                            : in out Numbers)
   with
     Pre  =>
       Model.Supported (Text)
       and then Factors.Shape (Ends)
       and then Ends'Length = Text'Length
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then Names'First = 1
       and then Names'Length = Text'Length
       and then Number_Cycles.Supported (D)
       and then Factors.Shape (E)
       and then E'Length = D'Length
       and then Pos'First = 1
       and then Pos'Length = D'Length
       and then D'Length <= SA'Length
       and then (for all I in Pos'Range =>
                   Pos (I) in Text'Range and then Names (Pos (I)) > 0)
       and then (for all I in 2 .. Pos'Last => Pos (I - 1) < Pos (I))
       and then (for all P in Names'Range =>
                   (if Names (P) > 0
                    then
                      Packing.Count (Names, P) in Pos'Range
                      and then Pos (Packing.Count (Names, P)) = P))
       and then Number_Cycles.Ordered (D, Factors.Rows_Of (E), Order)
       and then (for all I in D'Range =>
                   (for all J in D'Range =>
                      Number_Cycles.Key_LE
                        (D, Factors.Rows_Of (E) (I), Factors.Rows_Of (E) (J))
                      = Model.Key_LE
                          (Text,
                           Factors.Rows_Of (Ends) (Pos (I)),
                           Factors.Rows_Of (Ends) (Pos (J))))),
     Post =>
       Seed_List (Text, SA, Names, D'Length)
       and then In_Order (Text, Factors.Rows_Of (Ends), SA, D'Length);
   procedure Symbol_Order
     (Text : Symbols; Rows : BWT.Table; SA : Numbers; M : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then SA'First = 1
       and then M <= SA'Length
       and then (for all I in 1 .. M => SA (I) in Text'Range)
       and then In_Order (Text, Rows, SA, M),
     Post =>
       (for all I in 1 .. M =>
          (for all J in I .. M => Text (SA (I)) <= Text (SA (J))));
end BWT_Induced.Restoration;
