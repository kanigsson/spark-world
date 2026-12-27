--  A search partitions First .. Last into a prefix and a suffix.
--  Leftmost returns the first suffix position. Rightmost returns the
--  last prefix position. The requested cut must fit in Index_Type'Base.
--  The ordering conditions and result contracts are proof-only. They
--  never scan the data or add probes to a running search.

package Spark_Binary_Search
  with SPARK_Mode, Always_Terminates
is
   generic
      type Index_Type is (<>);
      type Element_Type (<>) is private;
      with function Get (Index : Index_Type) return Element_Type;
      with function Before (Left, Right : Element_Type) return Boolean;
      Leftmost : Boolean := True;
   function Index
     (First, Last, Start : Index_Type; Element : Element_Type)
      return Index_Type'Base
   with
     Pre  =>
       (Static =>
          (if First <= Last
           then
             Start in First .. Last
             and then (if Leftmost
                       then
                         (Last /= Index_Type'Base'Last
                          or else not Before (Get (Last), Element))
                         and then (for all I in First .. Last =>
                                     (for all J in I .. Last =>
                                        (if Before (Get (J), Element)
                                         then Before (Get (I), Element))))
                       else
                         (First /= Index_Type'Base'First
                          or else not Before (Element, Get (First)))
                         and then (for all I in First .. Last =>
                                     (for all J in I .. Last =>
                                        (if Before (Element, Get (I))
                                         then Before (Element, Get (J)))))))),
     Post =>
       (Static =>
          (if First > Last
           then Index'Result = (if Leftmost then First else Last)
           elsif Leftmost
           then
             Index'Result >= First
             and then (Index'Result <= Last
                       or else Index_Type'Pred (Index'Result) = Last)
             and then (for all I in First .. Last =>
                         Before (Get (I), Element) = (I < Index'Result))
           else
             Index'Result <= Last
             and then (Index'Result >= First
                       or else Index_Type'Succ (Index'Result) = First)
             and then (for all I in First .. Last =>
                         Before (Element, Get (I)) = (I > Index'Result))));

   generic
      type Index_Type is (<>);
      type Element_Type (<>) is private;
      with
        function Before
          (Index : Index_Type; Element : Element_Type) return Boolean;
   function Leftmost
     (First, Last, Start : Index_Type; Element : Element_Type)
      return Index_Type'Base
   with
     Pre  =>
       (Static =>
          (for all I in First .. Last =>
             (for all J in I .. Last =>
                (if Before (J, Element) then Before (I, Element))))),
     Post =>
       (Static =>
          (if First > Last
           then Leftmost'Result = First
           else
             Leftmost'Result >= First
             and then (Leftmost'Result <= Last
                       or else Index_Type'Pred (Leftmost'Result) = Last)
             and then (for all I in First .. Last =>
                         Before (I, Element) = (I < Leftmost'Result))));
   pragma
     Precondition
       (First > Last
          or else (Start in First .. Last
                   and then (Index_Type'Base'Last > Last
                             or else not Before (Last, Element))));

   generic
      type Index_Type is (<>);
      type Element_Type (<>) is private;
      with
        function Before
          (Element : Element_Type; Index : Index_Type) return Boolean;
   function Rightmost
     (First, Last, Start : Index_Type; Element : Element_Type)
      return Index_Type'Base
   with
     Pre  =>
       (Static =>
          (for all I in First .. Last =>
             (for all J in I .. Last =>
                (if Before (Element, I) then Before (Element, J))))),
     Post =>
       (Static =>
          (if First > Last
           then Rightmost'Result = Last
           else
             Rightmost'Result <= Last
             and then (Rightmost'Result >= First
                       or else Index_Type'Succ (Rightmost'Result) = First)
             and then (for all I in First .. Last =>
                         Before (Element, I) = (I > Rightmost'Result))));
   pragma
     Precondition
       (First > Last
          or else (Start in First .. Last
                   and then (Index_Type'Base'First < First
                             or else not Before (Element, First))));
end Spark_Binary_Search;
