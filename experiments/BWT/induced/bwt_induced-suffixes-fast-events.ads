with BWT_Induced.Suffixes.Fast.Layout;
with BWT_Induced.Suffixes.Fast.Schedule;

private package BWT_Induced.Suffixes.Fast.Events
  with SPARK_Mode, Ghost
is
   package L renames Fast.Layout;
   package F renames L.F;
   package O renames L.O;
   package S renames Fast.Schedule;

   function Describes
     (Text : Numbers; Loc : Slots; Full : Positions; A : S.Insertions)
      return Boolean
   is (L.Rows_Of (Text, Full)
       and then Loc'First = 1
       and then Loc'Last = Text'Last
       and then A'First = 1
       and then A'Last = Text'Last
       and then S.Ordered (A)
       and then (for all R in A'Range =>
                   A (R).Letter = Text (Full (R))
                   and then A (R).Forward = F.L_Type (Text, Full (R))
                   and then A (R).Source = L.Source (Text, Loc, Full (R))));

   function Build
     (Text : Numbers; Seeds, Loc : Slots; Full : Positions) return S.Insertions
   with
     Pre  => L.Placed (Text, Seeds, Loc) and then L.Rows_Of (Text, Full),
     Post => Describes (Text, Loc, Full, Build'Result);

   procedure Bounds
     (Text : Numbers;
      Loc  : Slots;
      Full : Positions;
      A    : S.Insertions;
      C    : Positive)
   with
     Pre  => Describes (Text, Loc, Full, A),
     Post =>
       S.Bucket (A, C, F.Through (Text, 1, C - 1), F.Through (Text, 1, C));

   function Output
     (Text    : Numbers;
      Seeds   : Slots;
      Full    : Positions;
      Forward : Boolean;
      Time    : Natural) return Natural
   is (if Time = 0
       then Text'Last
       elsif Forward
       then L.Emitted (L.Forward_Value (Text, Seeds (Time), Full (Time)))
       else L.Emitted (L.Backward_Value (Text, Full (Time))))
   with
     Pre  =>
       L.Rows_Of (Text, Full)
       and then Seeds'First = 1
       and then Seeds'Last = Text'Last
       and then (for all V of Seeds => V in 0 .. Text'Last)
       and then Time <= Text'Last
       and then (Forward or else Time > 0),
     Post => Output'Result in 0 .. Text'Last;

   procedure Unique_Write
     (Text       : Numbers;
      Seeds, Loc : Slots;
      Full       : Positions;
      A          : S.Insertions;
      Forward    : Boolean;
      Time       : Natural)
   with
     Pre  =>
       L.Placed (Text, Seeds, Loc)
       and then Describes (Text, Loc, Full, A)
       and then Time <= Text'Last
       and then (Forward or else Time > 0),
     Post =>
       (declare
          P : constant Natural := Output (Text, Seeds, Full, Forward, Time);
        begin
          (for all R in A'Range =>
             ((A (R).Forward = Forward and then A (R).Source = Time)
              = (P > 0 and then L.Row (Text, P) = R))));
end BWT_Induced.Suffixes.Fast.Events;
