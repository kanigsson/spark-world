with SPARK.Big_Integers; use SPARK.Big_Integers;
with SPARK.Containers.Functional.Infinite_Sequences;

--  A logical comparison table abstracts over the generic element type.
--  Missing cells report no match. Columns is needed even for an empty source.

package Edit_Grid
  with SPARK_Mode, Ghost => Static
is
   package Bits is new
     SPARK.Containers.Functional.Infinite_Sequences
       (Boolean,
        Use_Logical_Equality => True);
   type Row is record
      Matches : Bits.Sequence;
   end record;
   package Rows is new SPARK.Containers.Functional.Infinite_Sequences (Row);
   type Grid is record
      Data    : Rows.Sequence;
      Columns : Big_Natural;
   end record;

   function In_Row (R : Row; J : Big_Natural) return Boolean
   is (J > 0
       and then J <= Bits.Length (R.Matches)
       and then Bits.Get (R.Matches, J));

   function Equal_At (G : Grid; I, J : Big_Natural) return Boolean
   is (I > 0
       and then I <= Rows.Length (G.Data)
       and then J <= G.Columns
       and then In_Row (Rows.Get (G.Data, I), J));

   function Cell
     (Above, Left, Diagonal : Big_Natural; Same : Boolean) return Big_Natural
   is (Min
         (1 + Min (Above, Left),
          (if Same then Big_Integer'(0) else 2) + Diagonal));

   --  The prefix recurrence is defined on the entire natural grid.
   function Optimum (G : Grid; I, J : Big_Natural) return Big_Natural
   is (if I = 0
       then J
       elsif J = 0
       then I
       else
         Cell
           (Optimum (G, I - 1, J),
            Optimum (G, I, J - 1),
            Optimum (G, I - 1, J - 1),
            Equal_At (G, I, J)))
   with Subprogram_Variant => (Decreases => I + J);

   function Remaining (G : Grid; I, J : Big_Natural) return Big_Natural
   is (if I >= Rows.Length (G.Data)
       then Max (G.Columns - J, 0)
       elsif J >= G.Columns
       then Rows.Length (G.Data) - I
       else
         Cell
           (Remaining (G, I + 1, J),
            Remaining (G, I, J + 1),
            Remaining (G, I + 1, J + 1),
            Equal_At (G, I + 1, J + 1)))
   with
     Subprogram_Variant =>
       (Decreases => Max (Rows.Length (G.Data) - I + G.Columns - J, 0));

   function Eligible
     (G : Grid; X, J : Big_Natural; Keep : Boolean) return Boolean
   is (X > 0
       and then X <= Rows.Length (G.Data)
       and then J <= G.Columns
       and then (not Keep or else (J > 0 and then Equal_At (G, X, J))));

   function Through
     (G : Grid; X, J : Big_Natural; Keep : Boolean) return Big_Natural
   is (Optimum (G, Max (X - 1, 0), (if Keep then Max (J - 1, 0) else J))
       + (if Keep then Big_Integer'(0) else 1)
       + Remaining (G, X, J));

   function Flag
     (G : Grid; X, J, Distance : Big_Natural; Keep : Boolean) return Boolean
   is (Eligible (G, X, J, Keep) and then Distance = Through (G, X, J, Keep));
end Edit_Grid;
