with BWT_Induced.Factors;
with BWT_Induced.Cycles;
with BWT_Induced.Placement;

private generic
   type Symbol is (<>);
   type Symbols is array (Positive range <>) of Symbol;
   with package Model is new BWT_Induced.Cycles (Symbol, Symbols)with Ghost;
   with package Placing is new
     BWT_Induced.Placement (Symbol, Symbols, Model)with Ghost;
package BWT_Induced.Sorted_Seeding with SPARK_Mode is
   function Prefix
     (Text : Symbols; Marks, SA : Numbers; M : Natural) return Boolean
   is (Model.Seed_Input (Text, Marks)
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then M <= SA'Length
       and then (for all I in 1 .. M =>
                   SA (I) in Text'Range and then Marks (SA (I)) > 0)
       and then (for all I in 1 .. M =>
                   (for all J in I + 1 .. M =>
                      SA (I) /= SA (J)
                      and then Text (SA (I)) <= Text (SA (J)))))
   with Ghost;

   function Ordered
     (Text : Symbols; Rows : BWT.Table; SA : Numbers) return Boolean
   is (for all I in SA'Range =>
         (for all J in I .. SA'Last =>
            (if SA (I) > 0 and then SA (J) > 0
             then Model.Key_LE (Text, Rows (SA (I)), Rows (SA (J))))))
   with
     Ghost,
     Pre =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then (for all P of SA => P <= Text'Length);

   procedure Seed
     (Text                : Symbols;
      Ends, Marks, Bounds : Numbers;
      M                   : Natural;
      SA                  : in out Numbers;
      Cursor              : out Numbers)
   with
     Pre  =>
       Prefix (Text, Marks, SA, M)
       and then Placing.Buckets (Text, Bounds)
       and then Factors.Shape (Ends)
       and then Ends'Length = Text'Length
       and then Cursor'First = 1
       and then Cursor'Length = Bounds'Length
       and then (for all P in Marks'Range =>
                   (if Marks (P) > 0
                    then (for some I in 1 .. M => SA (I) = P)))
       and then (for all I in 1 .. M =>
                   (for all J in I .. M =>
                      Model.Key_LE
                        (Text,
                         Factors.Rows_Of (Ends) (SA (I)),
                         Factors.Rows_Of (Ends) (SA (J))))),
     Post =>
       Placing.Seeded (Text, Marks, Bounds, SA)
       and then Ordered (Text, Factors.Rows_Of (Ends), SA);
end BWT_Induced.Sorted_Seeding;
