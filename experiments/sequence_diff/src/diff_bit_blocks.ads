with Interfaces;

package Diff_Bit_Blocks
  with SPARK_Mode, Pure
is
   subtype Word is Interfaces.Unsigned_64;
   use type Word;
   Width : constant := 64;
   subtype Bit_Index is Natural range 0 .. Width - 1;
   subtype Difference is Integer range -1 .. 1;

   function Bit (Value : Word; K : Bit_Index) return Boolean
   is ((Value and Interfaces.Shift_Left (1, K)) /= 0);
   type Differences is record
      Plus, Minus : Word;
   end record;
   function At_Bit (V : Differences; K : Bit_Index) return Difference
   is (Boolean'Pos (Bit (V.Plus, K)) - Boolean'Pos (Bit (V.Minus, K)));
   function Disjoint (V : Differences) return Boolean
   is ((V.Plus and V.Minus) = 0);

   --  Relative to the northwest score, the three possible costs are
   --  vertical+1, horizontal+1, and the diagonal substitution cost.
   function Cell
     (Vertical, Horizontal : Difference; Equal : Boolean) return Integer
   is (Integer'Min
         (1 + Integer'Min (Vertical, Horizontal), Boolean'Pos (not Equal)));

   procedure Update
     (Previous             : Differences;
      Equal                : Word;
      Carry                : Difference;
      Vertical, Horizontal : out Differences)
   with
     Global => null,
     Always_Terminates,
     Pre    => Disjoint (Previous),
     Post   =>
       Disjoint (Vertical)
       and then Disjoint (Horizontal)
       and then (for all K in Bit_Index =>
                   At_Bit (Horizontal, K)
                   = Cell
                       (At_Bit (Previous, K),
                        (if K = 0 then Carry else At_Bit (Horizontal, K - 1)),
                        Bit (Equal, K))
                     - At_Bit (Previous, K)
                   and then At_Bit (Vertical, K)
                            = Cell
                                (At_Bit (Previous, K),
                                 (if K = 0
                                  then Carry
                                  else At_Bit (Horizontal, K - 1)),
                                 Bit (Equal, K))
                              - (if K = 0
                                 then Carry
                                 else At_Bit (Horizontal, K - 1)));
end Diff_Bit_Blocks;
