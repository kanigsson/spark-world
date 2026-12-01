with BWT_Induced.Suffixes.Fast.Order;

private package BWT_Induced.Suffixes.Fast.Prefixes
  with SPARK_Mode, Ghost
is
   use Order;

   function After
     (Text : Numbers; P : Positive; Width : Natural) return Positive
   is (if Width > Text'Last - P then Text'Last + 1 else P + Width)
   with
     Pre  => Word (Text) and then P <= Text'Last + 1,
     Post => After'Result in P .. Text'Last + 1;

   function Prefix
     (Text : Numbers; A, B : Positive; Width : Natural) return Relation
   is (if A = B or else Width = 0
       then Equal
       elsif A > Text'Last
       then Less
       elsif B > Text'Last
       then Greater
       elsif Text (A) < Text (B)
       then Less
       elsif Text (A) > Text (B)
       then Greater
       else Prefix (Text, A + 1, B + 1, Width - 1))
   with
     Pre                =>
       Word (Text) and then A <= Text'Last + 1 and then B <= Text'Last + 1,
     Subprogram_Variant => (Decreases => Width);

   procedure Concatenate
     (Text : Numbers; A, B : Positive; Width, Extra : Natural)
   with
     Pre                =>
       Word (Text)
       and then A <= Text'Last + 1
       and then B <= Text'Last + 1
       and then Width <= Integer'Last - Extra,
     Post               =>
       Prefix (Text, A, B, Width + Extra)
       = (if Prefix (Text, A, B, Width) /= Equal
          then Prefix (Text, A, B, Width)
          else
            Prefix
              (Text, After (Text, A, Width), After (Text, B, Width), Extra)),
     Subprogram_Variant => (Decreases => Width);

   procedure Decided_Prefix (Text : Numbers; A, B : Positive; Width : Natural)
   with
     Pre                =>
       Word (Text) and then A <= Text'Last + 1 and then B <= Text'Last + 1,
     Post               =>
       (if Prefix (Text, A, B, Width) /= Equal
        then Compare (Text, A, B) = Prefix (Text, A, B, Width)),
     Subprogram_Variant => (Decreases => Width);

   procedure Full_Prefix (Text : Numbers; A, B : Positive; Width : Natural)
   with
     Pre                =>
       Word (Text)
       and then A <= Text'Last + 1
       and then B <= Text'Last + 1
       and then Width > Text'Last - Positive'Max (A, B) + 1,
     Post               => Prefix (Text, A, B, Width) = Compare (Text, A, B),
     Subprogram_Variant => (Decreases => Width);

   function Numeric_Order (A, B : Integer) return Relation
   is (if A < B then Less elsif A > B then Greater else Equal);

   function Ranked
     (Text : Numbers; Rank : Slots; Width : Positive) return Boolean
   is (Word (Text)
       and then Rank'First = 1
       and then Rank'Last = Text'Last
       and then (for all R of Rank => R in 1 .. Text'Last)
       and then (for all A in Rank'Range =>
                   (for all B in Rank'Range =>
                      Numeric_Order (Rank (A), Rank (B))
                      = Prefix (Text, A, B, Width))));

   function Second (Rank : Slots; P : Positive; Width : Natural) return Natural
   is (if Width > Rank'Last - P then 0 else Rank (P + Width))
   with
     Pre =>
       Rank'First = 1
       and then P in Rank'Range
       and then (for all R of Rank => R in Rank'Range);

   procedure Double_Keys (Text : Numbers; Rank : Slots; A, B, Width : Positive)
   with
     Pre  =>
       Ranked (Text, Rank, Width)
       and then A in Rank'Range
       and then B in Rank'Range
       and then Width <= BWT.Max_Length,
     Post =>
       Prefix (Text, A, B, 2 * Width)
       = (if Rank (A) /= Rank (B)
          then Numeric_Order (Rank (A), Rank (B))
          else
            Numeric_Order (Second (Rank, A, Width), Second (Rank, B, Width)));
end BWT_Induced.Suffixes.Fast.Prefixes;
