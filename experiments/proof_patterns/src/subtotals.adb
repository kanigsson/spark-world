with Interfaces; use Interfaces;

package body Subtotals
  with SPARK_Mode
is
   function Window
     (S : String; C : Character; Skip, Size : Natural) return Natural
   is
      Part : Unsigned_8 := 0;
   begin
      for I in 1 .. Size loop
         Part := Part + Boolean'Pos (S (Skip + I) = C);
         pragma Loop_Invariant (Natural (Part) <= I);
         pragma
           Loop_Invariant
             (Natural (Part) + Hits (S, C, Skip) = Hits (S, C, Skip + I));
      end loop;
      return Natural (Part);
   end Window;

   function Batch (L : Lengths; Skip, Size : Natural) return Natural is
      Used : Unsigned_8 := 0;
   begin
      for I in 1 .. Size loop
         Used := Used + Unsigned_8 (L (Skip + I));
         pragma Loop_Invariant (Natural (Used) <= 3 * I);
         pragma
           Loop_Invariant
             (Natural (Used) + Bytes (L, Skip) = Bytes (L, Skip + I));
      end loop;
      return Natural (Used);
   end Batch;
end Subtotals;
