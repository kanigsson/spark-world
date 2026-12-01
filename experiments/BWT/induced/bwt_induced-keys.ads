with BWT_Induced.Cycles;
with BWT_Induced.Factors;
with BWT_Induced.Naming;

private generic
   type Symbol is (<>);
   type Symbols is array (Positive range <>) of Symbol;
   with package Model is new BWT_Induced.Cycles (Symbol, Symbols)with Ghost;
   with package Namer is new BWT_Induced.Naming (Symbol, Symbols);
package BWT_Induced.Keys with SPARK_Mode is
   use type BWT.Rotation;

   function Shift (R : BWT.Rotation; K : Natural) return BWT.Rotation
   is ((R.First, R.Length, (R.Offset + K) mod R.Length))
   with
     Ghost,
     Pre  =>
       R.Offset < R.Length
       and then R.Length <= BWT.Max_Length
       and then K <= 2 * BWT.Max_Length,
     Post =>
       Shift'Result.First = R.First
       and then Shift'Result.Length = R.Length
       and then Shift'Result.Offset < R.Length;

   function Phase
     (Text : Symbols; R : BWT.Rotation; K : Natural) return Natural
   is (if not Model.LE (Text, Shift (R, K), Shift (R, K + 1), 2 * Text'Length)
       then 0
       elsif not Model.LE
                   (Text, Shift (R, K + 1), Shift (R, K), 2 * Text'Length)
       then 2
       else 1)
   with
     Ghost,
     Pre =>
       Model.Supported (Text)
       and then BWT.Valid (R, Text'Length)
       and then K <= BWT.Max_Length;

   function Token_Equal
     (Text : Symbols; A, B : BWT.Rotation; K : Natural) return Boolean
   is (Model.Letter (Text, A, K) = Model.Letter (Text, B, K)
       and then Phase (Text, A, K) = Phase (Text, B, K))
   with
     Ghost,
     Pre =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then K <= BWT.Max_Length;

   function Token_LE
     (Text : Symbols; A, B : BWT.Rotation; K : Natural) return Boolean
   is (Model.Letter (Text, A, K) < Model.Letter (Text, B, K)
       or else (Model.Letter (Text, A, K) = Model.Letter (Text, B, K)
                and then Phase (Text, A, K) <= Phase (Text, B, K)))
   with
     Ghost,
     Pre =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then K <= BWT.Max_Length;

   -- Compare through the next LMS (inclusive). Distinct valid slices
   -- cannot have keys in a proper-prefix relation: both would terminate
   -- on the same first L/S transition.
   function Key_LE
     (Text : Symbols; A, B : BWT.Rotation; LA, LB : Natural) return Boolean
   is (for all K in 0 .. LA =>
         (if K <= LB
            and then (for all J in 0 .. K - 1 => Token_Equal (Text, A, B, J))
          then Token_LE (Text, A, B, K)))
   with
     Ghost,
     Pre      =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then LA <= BWT.Max_Length
       and then LB <= BWT.Max_Length,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");

   procedure Head_Order (Text : Symbols; A, B : BWT.Rotation; LA, LB : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then LA <= BWT.Max_Length
       and then LB <= BWT.Max_Length
       and then Token_LE (Text, A, B, 0)
       and then not Token_Equal (Text, A, B, 0),
     Post => Key_LE (Text, A, B, LA, LB);

   procedure Equal_Roots (Text : Symbols; A, B : BWT.Rotation)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then Token_LE (Text, A, B, 0),
     Post => Key_LE (Text, A, B, 0, 0);

   procedure Prepend (Text : Symbols; A, B : BWT.Rotation; LA, LB : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then BWT.Valid (A, Text'Length)
       and then BWT.Valid (B, Text'Length)
       and then LA < BWT.Max_Length
       and then LB < BWT.Max_Length
       and then Token_Equal (Text, A, B, 0)
       and then Key_LE (Text, Shift (A, 1), Shift (B, 1), LA, LB),
     Post => Key_LE (Text, A, B, LA + 1, LB + 1);

   procedure Current_Phase (Text : Symbols; R : BWT.Rotation)
   with
     Ghost,
     Pre  => Model.Supported (Text) and then BWT.Valid (R, Text'Length),
     Post =>
       Shift (R, 0) = R
       and then Shift (R, 1) = Model.Next_Rotation (R)
       and then Phase (Text, R, 0)
                = (if not Model.LE
                            (Text, R, Model.Next_Rotation (R), 2 * Text'Length)
                   then 0
                   elsif not Model.LE
                               (Text,
                                Model.Next_Rotation (R),
                                R,
                                2 * Text'Length)
                   then 2
                   else 1);

   procedure Periodic_Head_Order
     (Text : Symbols; Rows : BWT.Table; P, Q : Positive)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then P in Text'Range
       and then Q in Text'Range
       and then Token_LE (Text, Rows (P), Rows (Q), 0)
       and then not Token_Equal (Text, Rows (P), Rows (Q), 0),
     Post => Model.Key_LE (Text, Rows (P), Rows (Q));

   function Good_Slice
     (Text : Symbols; R : BWT.Rotation; Length : Positive) return Boolean
   is (Length <= R.Length - R.Offset
       and then Phase (Text, R, Length - 1) = 0
       and then Phase (Text, R, Length) = 2
       and then (for all K in 1 .. Length - 1 =>
                   (if Phase (Text, R, K - 1) = 0
                    then Phase (Text, R, K) /= 2)))
   with
     Ghost,
     Pre => Model.Supported (Text) and then BWT.Valid (R, Text'Length);

   procedure Name_Order
     (Text               : Symbols;
      Rows               : BWT.Table;
      SA, Lengths, Names : Numbers;
      M                  : Natural)
   with
     Ghost,
     Pre  =>
       Model.Supported (Text)
       and then Factors.Layout (Rows, Text'Length)
       and then SA'First = 1
       and then SA'Length = Text'Length
       and then M <= SA'Length
       and then Lengths'First = 1
       and then Lengths'Length = Text'Length
       and then Names'First = 1
       and then Names'Length = Text'Length
       and then (for all I in 1 .. M =>
                   SA (I) in Text'Range
                   and then Lengths (SA (I)) > 0
                   and then Good_Slice (Text, Rows (SA (I)), Lengths (SA (I))))
       and then (for all I in 1 .. M =>
                   (for all J in I .. M =>
                      Key_LE
                        (Text,
                         Rows (SA (I)),
                         Rows (SA (J)),
                         Lengths (SA (I)),
                         Lengths (SA (J)))
                      and then Names (SA (I)) <= Names (SA (J))))
       and then (for all I in 2 .. M =>
                   (if Names (SA (I - 1)) /= Names (SA (I))
                    then
                      not Namer.Same_Block
                            (Text,
                             SA (I - 1),
                             SA (I),
                             Lengths (SA (I - 1)),
                             Lengths (SA (I))))),
     Post =>
       (for all I in 1 .. M =>
          (for all J in 1 .. M =>
             (if Names (SA (I)) < Names (SA (J))
              then
                not Model.LE
                      (Text, Rows (SA (J)), Rows (SA (I)), 2 * Text'Length))));
end BWT_Induced.Keys;
