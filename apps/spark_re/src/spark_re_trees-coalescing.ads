--  Coalesce adjacent repetitions over the same byte set before
--  looking for a fixed-width length check. Preserve syntax demand.

generic
package Spark_Re_Trees.Coalescing with SPARK_Mode, Always_Terminates is
   type Change is private;
   function Original (Nodes : Tree; How : Change) return Tree
   with Ghost => Static;

   function Valid (Nodes : Tree; Root : Live_Node; How : Change) return Boolean
   with
     Ghost => Static,
     Pre   => Tree_Valid (Nodes),
     Post  => (if Valid'Result then Tree_Valid (Original (Nodes, How)));

   function Same (A, B : Tree) return Boolean
   is (A.Capacity = B.Capacity
       and then Same_Classes (A, B)
       and then (for all J in Live_Node => Get (A, J) = Get (B, J)))
   with Ghost => Static;

   procedure Lemma_Change_Frame (A, B : Tree; Root : Live_Node; How : Change)
   with
     Ghost  => Static,
     Global => null,
     Pre    =>
       Tree_Valid (A)
       and then Tree_Valid (B)
       and then Same (A, B)
       and then Valid (A, Root, How),
     Post   =>
       Valid (B, Root, How)
       and then Same (Original (A, How), Original (B, How));

   procedure Combine (Nodes : in out Tree; Root : Live_Node; How : out Change)
   with Global => null, Always_Terminates;
   pragma Precondition (Static => Tree_Valid (Nodes));

   pragma
     Postcondition
       (Static =>
          Tree_Valid (Nodes)
          and then Valid (Nodes, Root, How)
          and then Byte_Nodes (Nodes, Root) = Byte_Nodes (Nodes'Old, Root)
          and then Same (Original (Nodes, How), Nodes'Old));

   procedure Lemma_Equivalent
     (Nodes : Tree;
      Root  : Live_Node;
      How   : Change;
      Text  : String;
      Whole : Boolean)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Tree_Valid (Nodes) and then Valid (Nodes, Root, How),
     Post   =>
       Tree_Valid (Original (Nodes, How))
       and then Tree_Accepts (Original (Nodes, How), Root, Text, Whole)
                = Tree_Accepts (Nodes, Root, Text, Whole);

private
   type Change is record
      Parent, Left, Right : Node_Id := 0;
   end record;
end Spark_Re_Trees.Coalescing;
