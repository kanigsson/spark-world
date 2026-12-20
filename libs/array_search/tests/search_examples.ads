with Array_Search.Sorting;
with Array_Search; use Array_Search;

package Search_Examples
  with SPARK_Mode, Always_Terminates
is
   type Numbers is array (Positive range <>) of Integer;
   function Compare (Item, Target : Integer) return Relation
   is (if Item < Target then Before elsif Item = Target then Match else After);
   package Ascending is new Bounds (Integer, Numbers, Integer, Compare);
   package Number_Sort is new Array_Search.Sorting (Integer, Numbers, Compare);

   type Pair is record
      Key, Id : Integer;
   end record;
   type Pairs is array (Positive range <>) of Pair;
   function Descending (L, R : Pair) return Relation
   is (Compare (R.Key, L.Key));
   package Pair_Sort is new Array_Search.Sorting (Pair, Pairs, Descending);

   function Count (Data : Numbers; Target : Integer) return Natural
   with
     Pre  => (Static => Ascending.Ordered (Data, Target)),
     Post =>
       (Static => (Count'Result = 0) = (for all N of Data => N /= Target));
end Search_Examples;
