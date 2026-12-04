with BWT_Induced.Suffixes.Fast.Partial;
with BWT_Induced.Suffixes.Fast.Schedule;

--  An insertion records the row that emits a suffix and its destination
--  letter. Source zero is the implicit end in the forward scan.

private package BWT_Induced.Suffixes.Fast.Queue_Order
  with SPARK_Mode, Ghost
is
   package D renames Fast.Partial;
   package I renames D.I;
   package F renames D.F;
   package S renames Fast.Schedule;
   use type I.Stream;
   use type D.O.Relation;

   function Describes
     (Text  : Numbers;
      First : Positive;
      Phase : D.Phase;
      Rows  : Positions;
      A     : S.Insertions) return Boolean
   is (D.Rows_Of (Text, First, Phase, Rows)
       and then S.Ordered (A)
       and then A'Last = Rows'Last
       and then (for all R in A'Range =>
                   A (R).Letter = Text (Rows (R))
                   and then A (R).Forward = F.L_Type (Text, Rows (R))
                   and then A (R).Source
                            = D.Source (Text, First, Rows (R), Phase)));

   function Build
     (Text : Numbers; First : Positive; Phase : D.Phase; Rows : Positions)
      return S.Insertions
   with
     Pre  => D.Rows_Of (Text, First, Phase, Rows),
     Post => Describes (Text, First, Phase, Rows, Build'Result);

   procedure Bounds
     (Text  : Numbers;
      First : Positive;
      Phase : D.Phase;
      Rows  : Positions;
      A     : S.Insertions;
      C     : Positive)
   with
     Pre  => Describes (Text, First, Phase, Rows, A),
     Post =>
       S.Bucket
         (A,
          C,
          D.Remaining (Text, First, 1, C - 1, Phase),
          D.Remaining (Text, First, 1, C, Phase));

   function Stream_For (Forward : Boolean) return D.Phase
   is (if Forward then I.Forward else I.Backward);

   function Destination
     (Text : Numbers; P : Positive; Forward : Boolean) return D.Phase
   is (if F.L_Type (Text, P - 1)
       then (if Forward then I.Forward else I.Landmarks)
       else I.Backward)
   with Pre => D.O.Word (Text) and then P in 2 .. Text'Last;

   function Emit
     (Text    : Numbers;
      First   : Positive;
      Feed    : Positions;
      Forward : Boolean;
      Time    : Natural) return Positive
   is (if Time = 0 then Text'Last else Feed (Time) - 1)
   with
     Pre  =>
       D.Rows_Of (Text, First, Stream_For (Forward), Feed)
       and then Time <= Feed'Last
       and then (Forward or else Time > 0),
     Post => Emit'Result in First .. Text'Last;

   procedure Produced
     (Text    : Numbers;
      First   : Positive;
      Feed    : Positions;
      Forward : Boolean;
      Time    : Natural)
   with
     Pre  =>
       D.Rows_Of (Text, First, Stream_For (Forward), Feed)
       and then Time <= Feed'Last
       and then (Forward or else Time > 0),
     Post =>
       (declare
          P     : constant Positive := Emit (Text, First, Feed, Forward, Time);
          Phase : constant D.Phase := Destination (Text, P, Forward);
        begin
          F.L_Type (Text, P) = Forward
          and then I.Eligible (Text, First, P, Phase)
          and then D.Source (Text, First, P, Phase) = Time);

   procedure Unique_Write
     (Text       : Numbers;
      First      : Positive;
      Phase      : D.Phase;
      Rows, Feed : Positions;
      A          : S.Insertions;
      Forward    : Boolean;
      Time       : Natural)
   with
     Pre  =>
       Describes (Text, First, Phase, Rows, A)
       and then D.Rows_Of (Text, First, Stream_For (Forward), Feed)
       and then Time <= Feed'Last
       and then (Forward or else Time > 0)
       and then (if Forward then Phase /= I.Landmarks else Phase /= I.Forward),
     Post =>
       (declare
          P      : constant Positive :=
            Emit (Text, First, Feed, Forward, Time);
          Active : constant Boolean := Phase = Destination (Text, P, Forward);
        begin
          (for all R in A'Range =>
             ((A (R).Forward = Forward and then A (R).Source = Time)
              = (Active and then D.Row (Text, First, P, Phase) = R))));
end BWT_Induced.Suffixes.Fast.Queue_Order;
