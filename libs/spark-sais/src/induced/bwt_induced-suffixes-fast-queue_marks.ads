with BWT_Induced.Suffixes.Fast.Queue_Order;
with BWT_Induced.Suffixes.Fast.Fragment_Classes;
with BWT_Induced.Suffixes.Fast.Stamps;

--  Within one destination bucket, a new class begins when the source
--  class differs from that of the preceding write to the bucket.

private package BWT_Induced.Suffixes.Fast.Queue_Marks
  with SPARK_Mode, Ghost
is
   package Q renames Fast.Queue_Order;
   package D renames Q.D;
   package I renames Q.I;
   package F renames D.F;
   package O renames D.O;
   package S renames Q.S;
   package FC renames Fast.Fragment_Classes;
   use type I.Stream;
   use type O.Relation;

   function Label
     (Text : Numbers; Feed : Positions; Forward : Boolean; R : Natural)
      return Natural
   is (if R in Feed'Range
       then FC.Group (Text, Feed, Q.Stream_For (Forward), Forward, R)
       else 0)
   with Pre => FC.Usable (Text, Feed);

   function Previous
     (Text    : Numbers;
      Feed    : Positions;
      A       : S.Insertions;
      C       : Positive;
      Forward : Boolean;
      T       : Natural) return Natural
   is (Label
         (Text, Feed, Forward, Fast.Stamps.Prior (A, C, Forward, T, A'Last)))
   with Pre => FC.Usable (Text, Feed) and then S.Ordered (A);

   procedure At_Write
     (Text       : Numbers;
      First      : Positive;
      Phase      : D.Phase;
      Rows, Feed : Positions;
      A          : S.Insertions;
      Forward    : Boolean;
      T          : Natural)
   with
     Pre  =>
       Q.Describes (Text, First, Phase, Rows, A)
       and then D.Rows_Of (Text, First, Q.Stream_For (Forward), Feed)
       and then T <= Feed'Last
       and then (Forward or else T > 0)
       and then Phase
                = Q.Destination
                    (Text, Q.Emit (Text, First, Feed, Forward, T), Forward),
     Post =>
       (declare
          P : constant Positive := Q.Emit (Text, First, Feed, Forward, T);
          R : constant Natural := D.Row (Text, First, P, Phase);
        begin
          R in Rows'Range
          and then FC.Signed (Text, Rows, Phase, Forward, R)
                   = FC.Mark
                       (P,
                        T = 0
                        or else Previous (Text, Feed, A, Text (P), Forward, T)
                                /= Label (Text, Feed, Forward, T)));
end BWT_Induced.Suffixes.Fast.Queue_Marks;
