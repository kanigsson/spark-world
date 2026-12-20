--  Counts avoid constructing an invalid index one past the last element.

package Array_Search
  with Pure, SPARK_Mode, Always_Terminates
is
   type Relation is (Before, Match, After);

   generic
      type Element is private;
      type Vector is array (Positive range <>) of Element;
      type Key (<>) is private;
      with function Compare (Item : Element; Target : Key) return Relation;
   package Bounds is
      --  Only the relative order for this key matters. This also covers
      --  ordered, disjoint intervals compared with a single point.
      function Ordered (Data : Vector; Target : Key) return Boolean
      is (for all I in Data'Range =>
            (for all J in Data'Range =>
               (if I < J
                then
                  Compare (Data (I), Target) <= Compare (Data (J), Target))))
      with Ghost => Static;

      --  Count the elements strictly before Target.
      function Lower_Bound (Data : Vector; Target : Key) return Natural
      with
        Pre  => (Static => Ordered (Data, Target)),
        Post =>
          (Static =>
             Lower_Bound'Result <= Data'Length
             and then (for all I in Data'Range =>
                         (I - Data'First < Lower_Bound'Result)
                         = (Compare (Data (I), Target) = Before)));

      --  Count those before or matching Target.
      function Upper_Bound (Data : Vector; Target : Key) return Natural
      with
        Pre  => (Static => Ordered (Data, Target)),
        Post =>
          (Static =>
             Upper_Bound'Result <= Data'Length
             and then (for all I in Data'Range =>
                         (I - Data'First < Upper_Bound'Result)
                         = (Compare (Data (I), Target) /= After)));
   end Bounds;
end Array_Search;
