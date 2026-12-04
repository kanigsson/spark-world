with BWT_Induced.Suffixes.Fast.Events;

private package BWT_Induced.Suffixes.Fast.Cursors
  with SPARK_Mode, Ghost
is
   package E renames Fast.Events;
   package S renames E.S;
   package F renames E.F;
   package L renames E.L;

   function Value
     (Text    : Numbers;
      A       : S.Insertions;
      Forward : Boolean;
      Time    : Natural;
      C       : Positive) return Integer
   is (if Forward
       then F.Through (Text, 1, C - 1) + 1 + S.Count (A, C, True, Time, A'Last)
       else F.Through (Text, 1, C) - S.Count (A, C, False, Time, A'Last))
   with
     Pre  =>
       E.O.Word (Text)
       and then Text'Length >= 2
       and then A'First = 1
       and then A'Last = Text'Last,
     Post => Value'Result in -BWT.Max_Length .. 2 * BWT.Max_Length;

   function Exact
     (Text    : Numbers;
      A       : S.Insertions;
      B       : Bucket_Values;
      Forward : Boolean;
      Time    : Natural) return Boolean
   is (E.O.Word (Text)
       and then Text'Length >= 2
       and then A'First = 1
       and then A'Last = Text'Last
       and then B'First = 0
       and then B'Last in 0 .. BWT.Max_Length - 1
       and then (for all C in B'Range =>
                   B (C) = Value (Text, A, Forward, Time, C + 1)));

   procedure Initial
     (Text : Numbers; A : S.Insertions; B : Bucket_Values; Forward : Boolean)
   with
     Pre  =>
       E.O.Word (Text)
       and then Text'Length >= 2
       and then S.Ordered (A)
       and then A'Last = Text'Last
       and then (for all V of A => V.Source <= A'Last)
       and then B'First = 0
       and then B'Last in 0 .. BWT.Max_Length - 1
       and then (for all C in B'Range =>
                   B (C)
                   = (if Forward
                      then F.Through (Text, 1, C) + 1
                      else F.Through (Text, 1, C + 1))),
     Post => Exact (Text, A, B, Forward, (if Forward then 0 else A'Last));

   function Changed
     (B, After : Bucket_Values;
      A        : S.Insertions;
      Forward  : Boolean;
      R        : Natural) return Boolean
   is (B'First = 0
       and then B'Last in 0 .. BWT.Max_Length - 1
       and then After'First = 0
       and then After'Last = B'Last
       and then R in 0 .. A'Last
       and then A'First = 1
       and then (for all V of B => V in -BWT.Max_Length .. 2 * BWT.Max_Length)
       and then (for all C in B'Range =>
                   After (C)
                   = B (C)
                     + (if R > 0 and then A (R).Letter = C + 1
                        then (if Forward then 1 else -1)
                        else 0)));

   procedure Advance
     (Text     : Numbers;
      A        : S.Insertions;
      B, After : Bucket_Values;
      Forward  : Boolean;
      Time, R  : Natural)
   with
     Pre  =>
       S.Ordered (A)
       and then Exact (Text, A, B, Forward, Time)
       and then Changed (B, After, A, Forward, R)
       and then Time <= A'Last
       and then (Forward or else Time > 0)
       and then (for all J in A'Range =>
                   ((A (J).Forward = Forward and then A (J).Source = Time)
                    = (J = R))),
     Post => Exact (Text, A, After, Forward, S.Next_Time (Time, Forward));

   procedure At_Row
     (Text : Numbers;
      Loc  : Slots;
      Full : Positions;
      A    : S.Insertions;
      B    : Bucket_Values;
      P    : Positive)
   with
     Pre  =>
       E.Describes (Text, Loc, Full, A)
       and then P in Text'Range
       and then L.Source (Text, Loc, P) in 0 .. Text'Last
       and then Exact (Text, A, B, F.L_Type (Text, P), L.Source (Text, Loc, P))
       and then Text (P) - 1 in B'Range,
     Post => B (Text (P) - 1) = L.Row (Text, P);
end BWT_Induced.Suffixes.Fast.Cursors;
