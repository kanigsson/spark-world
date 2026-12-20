--  Compare must define a total preorder. Use full element equality for
--  multiplicities even when distinct records compare as Match.

generic
   type Element is private;
   type Vector is array (Positive range <>) of Element;
   with function Compare (Left, Right : Element) return Relation;
package Array_Search.Sorting with Pure, SPARK_Mode, Always_Terminates is
   function Sorted (Data : Vector) return Boolean
   is (for all I in Data'Range =>
         (for all J in Data'Range =>
            (if I < J then Compare (Data (I), Data (J)) /= After)))
   with Ghost => Static;

   function Occurrences (Data : Vector; Item : Element) return Natural
   is (if Data'Length = 0
       then 0
       else
         Occurrences (Data (Data'First .. Data'Last - 1), Item)
         + Boolean'Pos (Data (Data'Last) = Item))
   with
     Ghost              => Static,
     Subprogram_Variant => (Decreases => Data'Length),
     Post               => Occurrences'Result <= Data'Length;

   function Permutation (Original, Result : Vector) return Boolean
   is (Original'Length = Result'Length
       and then (for all X of Original =>
                   Occurrences (Original, X) = Occurrences (Result, X)))
   with Ghost => Static;

   --  Constant workspace, quadratic comparisons, no stability guarantee.
   procedure Sort (Data : in out Vector)
   with
     Post => (Static => Sorted (Data) and then Permutation (Data'Old, Data));
end Array_Search.Sorting;
