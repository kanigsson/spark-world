with BWT_Induced.Suffixes.Fast.Finite;
with BWT_Induced.Suffixes.Fast.Order;
with BWT_Induced.Suffixes.Fast.Induction;
with BWT_Induced.Suffixes.Fast.Tags;

private package BWT_Induced.Suffixes.Fast.Layout
  with SPARK_Mode, Ghost
is
   package O renames Fast.Order;
   package F renames Fast.Finite;
   use type O.Relation;

   function Row (Text : Numbers; P : Positive) return Natural
   is (Induction.Rank (Text, 1, P, Induction.Complete, Text'Last))
   with Pre => O.Word (Text) and then P in Text'Range;

   --  L suffixes leave room for every LMS suffix at the end of their bucket.
   procedure Bucket (Text : Numbers; P : Positive)
   with
     Pre  => O.Word (Text) and then Text'Length >= 2 and then P in Text'Range,
     Post =>
       Row (Text, P)
       in F.Through (Text, 1, Text (P) - 1)
        + 1
        .. F.Through (Text, 1, Text (P))
       and then (if P = Text'Last
                 then Row (Text, P) = F.Through (Text, 1, Text (P) - 1) + 1)
       and then (if F.L_Type (Text, P)
                 then
                   Row (Text, P)
                   <= F.Through (Text, 1, Text (P))
                      - F.Occ (Text, 2, Text (P), False, True));

   function Rows_Of (Text : Numbers; Full : Positions) return Boolean
   is (O.Word (Text)
       and then Text'Length >= 2
       and then Full'First = 1
       and then Full'Last = Text'Last
       and then (for all I in Full'Range => Full (I) in Text'Range)
       and then (for all P in Text'Range => Row (Text, P) in Full'Range)
       and then (for all P in Text'Range => Full (Row (Text, P)) = P)
       and then (for all I in Full'Range => Row (Text, Full (I)) = I));

   function All_Rows (Text : Numbers) return Positions
   with
     Pre  => O.Word (Text) and then Text'Length >= 2,
     Post => Rows_Of (Text, All_Rows'Result);
   function Placed (Text : Numbers; Seeds, Loc : Slots) return Boolean
   is (O.Seeded (Text, Seeds)
       and then Loc'First = 1
       and then Loc'Last = Text'Last
       and then (for all V of Seeds => V in 0 .. Text'Last)
       and then (for all P in Text'Range =>
                   (if P > 1 and then F.Seed (Text, P)
                    then Loc (P) in Seeds'Range and then Seeds (Loc (P)) = P
                    else Loc (P) = 0))
       and then (for all R in Seeds'Range =>
                   (if Seeds (R) > 0 then Loc (Seeds (R)) = R)));

   function Locations (Text : Numbers; Seeds : Slots) return Slots
   with
     Pre  => O.Seeded (Text, Seeds),
     Post => Placed (Text, Seeds, Locations'Result);

   function Visited (Text : Numbers; P : Positive) return Boolean
   is (F.L_Type (Text, P) or else (P > 1 and then F.Seed (Text, P)))
   with Pre => O.Word (Text) and then P in Text'Range;

   function Visit (Text : Numbers; Loc : Slots; P : Positive) return Integer
   is (if F.L_Type (Text, P) then Row (Text, P) else Loc (P))
   with
     Pre =>
       O.Word (Text)
       and then Loc'First = 1
       and then Loc'Last = Text'Last
       and then P in Text'Range;

   --  The forward scan visits the L suffixes at final rows and the LMS
   --  suffixes at their initial rows. Both subsequences have the same order.
   procedure Visit_Order (Text : Numbers; Seeds, Loc : Slots; P, Q : Positive)
   with
     Pre  =>
       Placed (Text, Seeds, Loc)
       and then P in Text'Range
       and then Q in Text'Range
       and then Visited (Text, P)
       and then Visited (Text, Q),
     Post =>
       Visit (Text, Loc, P) in Text'Range
       and then Visit (Text, Loc, Q) in Text'Range
       and then ((Visit (Text, Loc, P) < Visit (Text, Loc, Q))
                 = (O.Compare (Text, P, Q) = O.Less))
       and then ((Visit (Text, Loc, P) = Visit (Text, Loc, Q)) = (P = Q));

   procedure Through_Order (Text : Numbers; P : Positive; Low, High : Natural)
   with
     Pre                =>
       O.Word (Text) and then P <= Text'Last + 1 and then Low <= High,
     Post               =>
       F.Through (Text, P, Low) <= F.Through (Text, P, High),
     Subprogram_Variant => (Decreases => Text'Last - P);
   --  The source of an insertion is the row at which its successor is read.
   --  Row zero supplies the implicit end before the forward scan starts.
   function Source (Text : Numbers; Loc : Slots; P : Positive) return Integer
   is (if P = Text'Last
       then 0
       elsif F.L_Type (Text, P)
       then Visit (Text, Loc, P + 1)
       else Row (Text, P + 1))
   with
     Pre =>
       O.Word (Text)
       and then P in Text'Range
       and then Loc'First = 1
       and then Loc'Last = Text'Last;

   procedure Direction (Text : Numbers; Seeds, Loc : Slots; P : Positive)
   with
     Pre  => Placed (Text, Seeds, Loc) and then P in Text'Range,
     Post =>
       Row (Text, P) in Text'Range
       and then Source (Text, Loc, P) in 0 .. Text'Last
       and then (if P < Text'Last then Source (Text, Loc, P) > 0)
       and then (if F.L_Type (Text, P)
                 then Source (Text, Loc, P) < Row (Text, P)
                 else Source (Text, Loc, P) > Row (Text, P));

   procedure Sources_In_Order
     (Text : Numbers; Seeds, Loc : Slots; P, Q : Positive)
   with
     Pre  =>
       Placed (Text, Seeds, Loc)
       and then P in Text'Range
       and then Q in Text'Range
       and then Text (P) = Text (Q)
       and then F.L_Type (Text, P) = F.L_Type (Text, Q)
       and then Row (Text, P) < Row (Text, Q),
     Post => Source (Text, Loc, P) < Source (Text, Loc, Q);
   function Forward_Value
     (Text : Numbers; Seed : Natural; P : Positive) return Natural
   is (if F.L_Type (Text, P)
       then
         P
         + (if P > 1 and then not F.L_Type (Text, P - 1) then Tags.Flag else 0)
       else Seed)
   with
     Pre  =>
       O.Word (Text) and then P in Text'Range and then Seed <= Tags.Flag - 1,
     Post => Forward_Value'Result in Tags.Row;

   function Backward_Value (Text : Numbers; P : Positive) return Natural
   is (P + (if F.L_Type (Text, Positive'Max (1, P - 1)) then Tags.Flag else 0))
   with
     Pre  => O.Word (Text) and then P in Text'Range,
     Post => Backward_Value'Result in Tags.Row;

   function Emitted (V : Natural) return Natural
   is (if V in 2 .. Tags.Flag - 1 then V - 1 else 0);

   procedure Forward_Read
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions; I : Positive)
   with
     Pre  =>
       Placed (Text, Seeds, Loc)
       and then Rows_Of (Text, Full)
       and then I in Full'Range,
     Post =>
       (if Emitted (Forward_Value (Text, Seeds (I), Full (I))) > 0
        then
          (declare
             P : constant Positive :=
               Emitted (Forward_Value (Text, Seeds (I), Full (I)));
           begin
             P in 1 .. Text'Last - 1
             and then F.L_Type (Text, P)
             and then Source (Text, Loc, P) = I));

   procedure Forward_Write
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions; P : Positive)
   with
     Pre  =>
       Placed (Text, Seeds, Loc)
       and then Rows_Of (Text, Full)
       and then P in 1 .. Text'Last - 1
       and then F.L_Type (Text, P),
     Post =>
       Source (Text, Loc, P) in Text'Range
       and then Emitted
                  (Forward_Value
                     (Text,
                      Seeds (Source (Text, Loc, P)),
                      Full (Source (Text, Loc, P))))
                = P;

   procedure Backward_Read
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions; I : Positive)
   with
     Pre  =>
       Placed (Text, Seeds, Loc)
       and then Rows_Of (Text, Full)
       and then I in Full'Range,
     Post =>
       (if Emitted (Backward_Value (Text, Full (I))) > 0
        then
          (declare
             P : constant Positive :=
               Emitted (Backward_Value (Text, Full (I)));
           begin
             P in 1 .. Text'Last - 1
             and then not F.L_Type (Text, P)
             and then Source (Text, Loc, P) = I));

   procedure Backward_Write
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions; P : Positive)
   with
     Pre  =>
       Placed (Text, Seeds, Loc)
       and then Rows_Of (Text, Full)
       and then P in Text'Range
       and then not F.L_Type (Text, P),
     Post =>
       Source (Text, Loc, P) in Text'Range
       and then Emitted (Backward_Value (Text, Full (Source (Text, Loc, P))))
                = P;
end BWT_Induced.Suffixes.Fast.Layout;
