private package Geometry.Ordering
  with SPARK_Mode
is
   type Indices is array (Positive range <>) of Positive;

   subtype Sort_Key is Wide range 0 .. 2**64 - 1;
   type Keys is array (Positive range <>) of Sort_Key;
   function Key (P : Point) return Sort_Key
   is ((Wide (P.X) + 2**31) * 2**32 + Wide (P.Y) + 2**31);

   function Permutation (Order, Rank : Indices) return Boolean
   is (Order'First = Rank'First
       and then Order'Last = Rank'Last
       and then (for all I in Order'Range =>
                   Order (I) in Rank'Range and then Rank (Order (I)) = I)
       and then (for all I in Rank'Range =>
                   Rank (I) in Order'Range and then Order (Rank (I)) = I))
   with Ghost;

   function Sorted
     (P : Keys; Order : Indices; Lo, Hi : Positive) return Boolean
   is (for all I in Lo .. Hi =>
         (for all J in I .. Hi => P (Order (I)) <= P (Order (J))))
   with
     Ghost,
     Pre =>
       Lo in Order'Range
       and then Hi in Order'Range
       and then (for all I in Lo .. Hi => Order (I) in P'Range);

   procedure Sort (P : Keys; Order, Rank : out Indices)
   with
     Pre  =>
       Order'First = P'First
       and Order'Last = P'Last
       and Rank'First = P'First
       and Rank'Last = P'Last,
     Post =>
       Permutation (Order, Rank)
       and then (if P'Length > 0 then Sorted (P, Order, P'First, P'Last));
end Geometry.Ordering;
