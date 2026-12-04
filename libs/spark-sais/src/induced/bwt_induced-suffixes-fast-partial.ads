with BWT_Induced.Suffixes.Fast.Induction;
with BWT_Induced.Suffixes.Fast.Finite;
with BWT_Induced.Suffixes.Fast.Order;

--  Rows in the two induction scans are ordered by their finite LMS
--  fragments. A tie is resolved by text position. The landmark stream
--  uses the same ranking to locate the names emitted by the reverse scan.

private package BWT_Induced.Suffixes.Fast.Partial
  with SPARK_Mode, Ghost
is
   package I renames Fast.Induction;
   package F renames Fast.Finite;
   package O renames Fast.Order;
   use type I.Stream;
   subtype Phase is I.Stream range I.Forward .. I.Landmarks;

   function Valid (Text : Numbers; First : Positive) return Boolean
   is (O.Word (Text)
       and then First in 2 .. Text'Last
       and then F.Seed (Text, First));

   function Remaining
     (Text : Numbers; First, From : Positive; C : Natural; S : Phase)
      return Natural
   is (F.Population
         (Text,
          Positive'Max (First + 1, From),
          C,
          (case S is
             when I.Forward   => F.Left,
             when I.Backward  => F.Right,
             when I.Landmarks => F.Seeds_Only))
       + Boolean'Pos
           (S = I.Landmarks and then From <= First and then Text (First) <= C))
   with
     Pre  => Valid (Text, First) and then From <= Text'Last + 1,
     Post => Remaining'Result <= Text'Last - From + 1;

   procedure Next (Text : Numbers; First, P : Positive; C : Natural; S : Phase)
   with
     Pre  => Valid (Text, First) and then P in Text'Range,
     Post =>
       Remaining (Text, First, P, C, S)
       = Remaining (Text, First, P + 1, C, S)
         + Boolean'Pos (I.Eligible (Text, First, P, S) and then Text (P) <= C);

   function Row (Text : Numbers; First, P : Positive; S : Phase) return Natural
   is (I.Rank (Text, First, P, S, Text'Last))
   with Pre => Valid (Text, First) and then P in Text'Range;

   procedure Bucket (Text : Numbers; First, P : Positive; S : Phase)
   with
     Pre  =>
       Valid (Text, First)
       and then P in Text'Range
       and then I.Eligible (Text, First, P, S),
     Post =>
       Row (Text, First, P, S)
       in Remaining (Text, First, 1, Text (P) - 1, S)
        + 1
        .. Remaining (Text, First, 1, Text (P), S)
       and then (if P = Text'Last
                 then
                   Row (Text, First, P, S)
                   = Remaining (Text, First, 1, Text (P) - 1, S) + 1);

   function End_L
     (Text : Numbers; First, C : Positive; S : Phase) return Integer
   is (Remaining (Text, First, 1, C, S)
       - F.Occ (Text, First + 1, C, False, S = I.Forward))
   with Pre => Valid (Text, First) and then S /= I.Landmarks;
   procedure Type_Bound (Text : Numbers; First, P : Positive; S : Phase)
   with
     Pre  =>
       Valid (Text, First)
       and then S /= I.Landmarks
       and then P in Text'Range
       and then I.Eligible (Text, First, P, S),
     Post =>
       ((Row (Text, First, P, S) <= End_L (Text, First, Text (P), S))
        = F.L_Type (Text, P));
   procedure Seed_Position (Text : Numbers; First, P : Positive)
   with
     Pre  =>
       Valid (Text, First)
       and then P in First + 1 .. Text'Last
       and then F.Seed (Text, P),
     Post =>
       Row (Text, First, P, I.Forward)
       = F.Seed_Cursor (Text, First, P + 1, Text (P));
   function Total (Text : Numbers; First : Positive; S : Phase) return Natural
   is (Remaining (Text, First, 1, Natural'Last, S))
   with Pre => Valid (Text, First);

   function Rows_Of
     (Text : Numbers; First : Positive; S : Phase; A : Positions)
      return Boolean
   is (Valid (Text, First)
       and then A'First = 1
       and then A'Last = Total (Text, First, S)
       and then (for all R in A'Range =>
                   A (R) in Text'Range
                   and then I.Eligible (Text, First, A (R), S)
                   and then Row (Text, First, A (R), S) = R)
       and then (for all P in Text'Range =>
                   (if I.Eligible (Text, First, P, S)
                    then
                      Row (Text, First, P, S) in A'Range
                      and then A (Row (Text, First, P, S)) = P)));

   procedure Rank_Permutation
     (Text : Numbers; First : Positive; S : Phase; List, Map : Positions)
   with
     Pre  =>
       Valid (Text, First)
       and then List'First = 1
       and then List'Length <= Text'Length
       and then Map'First = 1
       and then Map'Last = List'Last
       and then (for all P of List =>
                   P in Text'Range and then I.Eligible (Text, First, P, S))
       and then (for all R in Map'Range =>
                   Map (R) in Map'Range
                   and then Map (R) = Row (Text, First, List (R), S))
       and then (for all R in List'Range =>
                   (for all J in R + 1 .. List'Last => List (R) /= List (J))),
     Post => BWT.Ranks.Permutation (Map);

   function All_Rows
     (Text : Numbers; First : Positive; S : Phase) return Positions
   with
     Pre  => Valid (Text, First),
     Post => Rows_Of (Text, First, S, All_Rows'Result);
   function Source
     (Text : Numbers; First, P : Positive; S : Phase) return Natural
   is (if S = I.Forward and then not F.L_Type (Text, P)
       then P
       elsif P = Text'Last
       then 0
       else
         Row
           (Text,
            First,
            P + 1,
            (if F.L_Type (Text, P) then I.Forward else I.Backward)))
   with Pre => Valid (Text, First) and then P in Text'Range;

   procedure Direction (Text : Numbers; First, P : Positive; S : Phase)
   with
     Pre  =>
       Valid (Text, First)
       and then P in Text'Range
       and then I.Eligible (Text, First, P, S),
     Post =>
       (if S = I.Forward and then F.L_Type (Text, P)
        then Source (Text, First, P, S) < Row (Text, First, P, S)
        elsif S = I.Backward and then not F.L_Type (Text, P)
        then Row (Text, First, P, S) < Source (Text, First, P, S))
       and then (if not (S = I.Forward and then not F.L_Type (Text, P))
                   and then P /= Text'Last
                 then
                   I.Eligible
                     (Text,
                      First,
                      P + 1,
                      (if F.L_Type (Text, P) then I.Forward else I.Backward)));

   procedure Record_Order (Text : Numbers; First, P, Q : Positive; S : Phase)
   with
     Pre  =>
       Valid (Text, First)
       and then P in Text'Range
       and then Q in Text'Range
       and then I.Eligible (Text, First, P, S)
       and then I.Eligible (Text, First, Q, S)
       and then Row (Text, First, P, S) < Row (Text, First, Q, S),
     Post =>
       Text (P) <= Text (Q)
       and then (if Text (P) = Text (Q)
                 then
                   (if F.L_Type (Text, P) = F.L_Type (Text, Q)
                    then
                      Source (Text, First, P, S) < Source (Text, First, Q, S)
                    else F.L_Type (Text, P)));
end BWT_Induced.Suffixes.Fast.Partial;
