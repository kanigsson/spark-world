with BWT_Induced.Suffixes.Fast.Partial;

--  A negative position marks the first member of a class in scan order.
--  Group counts those boundaries in either scan direction.

private package BWT_Induced.Suffixes.Fast.Fragment_Classes
  with SPARK_Mode, Ghost
is
   package D renames Fast.Partial;
   package I renames D.I;
   package F renames D.F;
   package O renames D.O;
   use type O.Relation;
   use type I.Stream;

   function Usable (Text : Numbers; Rows : Positions) return Boolean
   is (O.Word (Text)
       and then Rows'First = 1
       and then Rows'Length <= Text'Length
       and then (for all P of Rows => P in Text'Range));

   function Start
     (Text : Numbers; Rows : Positions; S : D.Phase; R : Positive)
      return Boolean
   is (R = 1 or else I.Key_Order (Text, Rows (R - 1), Rows (R), S) /= O.Equal)
   with Pre => Usable (Text, Rows) and then R in Rows'Range;

   function Last
     (Text : Numbers; Rows : Positions; S : D.Phase; R : Positive)
      return Boolean
   is (R = Rows'Last
       or else I.Key_Order (Text, Rows (R), Rows (R + 1), S) /= O.Equal)
   with Pre => Usable (Text, Rows) and then R in Rows'Range;

   function Group
     (Text    : Numbers;
      Rows    : Positions;
      S       : D.Phase;
      Forward : Boolean;
      R       : Natural) return Natural
   is (if R not in Rows'Range
       then 0
       elsif Forward
       then
         Group (Text, Rows, S, True, R - 1)
         + Boolean'Pos (Start (Text, Rows, S, R))
       else
         Group (Text, Rows, S, False, R + 1)
         + Boolean'Pos (Last (Text, Rows, S, R)))
   with
     Pre                => Usable (Text, Rows) and then R <= Rows'Last + 1,
     Post               =>
       Group'Result
       <= (if R not in Rows'Range
           then 0
           elsif Forward
           then R
           else Rows'Last - R + 1)
       and then (if R in Rows'Range then Group'Result > 0),
     Subprogram_Variant =>
       (Decreases => (if Forward then R else Rows'Last + 1 - R));

   procedure Ordered_Pair
     (Text  : Numbers;
      First : Positive;
      Rows  : Positions;
      S     : D.Phase;
      J, K  : Positive)
   with
     Pre  =>
       D.Rows_Of (Text, First, S, Rows)
       and then J in Rows'Range
       and then K in J .. Rows'Last,
     Post => I.Key_Order (Text, Rows (J), Rows (K), S) /= O.Greater;

   procedure Between
     (Text    : Numbers;
      First   : Positive;
      Rows    : Positions;
      S       : D.Phase;
      Forward : Boolean;
      J, K    : Positive)
   with
     Pre                =>
       D.Rows_Of (Text, First, S, Rows)
       and then J in Rows'Range
       and then K in J .. Rows'Last,
     Post               =>
       (Group (Text, Rows, S, Forward, J) = Group (Text, Rows, S, Forward, K))
       = (I.Key_Order (Text, Rows (J), Rows (K), S) = O.Equal)
       and then (if Forward
                 then
                   Group (Text, Rows, S, True, J)
                   <= Group (Text, Rows, S, True, K)
                 else
                   Group (Text, Rows, S, False, J)
                   >= Group (Text, Rows, S, False, K)),
     Subprogram_Variant => (Decreases => K - J);

   function Mark (P : Positive; Boundary : Boolean) return Integer
   is (if Boundary then -P else P);

   function Signed
     (Text    : Numbers;
      Rows    : Positions;
      S       : D.Phase;
      Forward : Boolean;
      R       : Positive) return Integer
   is (Mark
         (Rows (R),
          (if Forward
           then Start (Text, Rows, S, R)
           else Last (Text, Rows, S, R))))
   with Pre => Usable (Text, Rows) and then R in Rows'Range;
end BWT_Induced.Suffixes.Fast.Fragment_Classes;
