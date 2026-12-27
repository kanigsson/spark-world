with Sequence_Diffs.Distances.Correspondence.Bands;

generic
   with package Narrow is new
     Sequence_Diffs.Distances.Correspondence.Bands (<>);
package Sequence_Diffs.Distances.Correspondence.History with SPARK_Mode, Pure
is
   --  A query tracks ONE element. Its possible positions are alternatives,
   --  never a request to match all these elements in the same script.
   type Positions is array (Positive range <>) of Boolean with Pack;

   generic
      type Matrix (<>) is private;
      with
        function Read (Map : Matrix; X : Positive; J : Count) return Crossing;
   package Steps is
      function Can_Start
        (Map : Matrix; I : Positive; Last : Count) return Boolean
      is (for some J in 0 .. Last => Read (Map, I, J).Delete)
      with Ghost;

      --  Orient the comparison from child to parent. Deleting a line
      --  in this direction means it can originate in the child.
      procedure Advance
        (Map        : Matrix;
         Active     : Positions;
         Parents    : out Positions;
         Introduced : out Boolean)
      with
        Global => null,
        Always_Terminates,
        Pre    =>
          Active'First = 1
          and then Active'Last in Count
          and then Parents'First = 1
          and then Parents'Last in Count,
        Post   =>
          Introduced
          = (for some I in Active'Range =>
               Active (I) and then Can_Start (Map, I, Parents'Last))
          and then (for all J in Parents'Range =>
                      Parents (J)
                      = (for some I in Active'Range =>
                           Active (I) and then Read (Map, I, J).Keep));
   end Steps;

   function Lookup (Map : Table; X : Positive; J : Count) return Crossing
   is (if X in Map'Range (1) and then J in Map'Range (2)
       then Map (X, J)
       else (False, False));
   function Lookup (Map : Narrow.Band; X : Positive; J : Count) return Crossing
   is (if X in Map'Range (1) then Narrow.Get (Map, X, J) else (False, False));

end Sequence_Diffs.Distances.Correspondence.History;
