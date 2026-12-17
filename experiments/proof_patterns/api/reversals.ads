with Vectors; use Vectors;

package Reversals
  with SPARK_Mode, Pure, Always_Terminates
is
   procedure In_Place (V : in out Vector)
   with
     Post =>
       Length (V) = Length (V'Old)
       and then (for all K in 1 .. Length (V) =>
                   Model (V) (K) = Model (V'Old) (Length (V) + 1 - K));

   function Rebuilt (V : Vector) return Vector
   with
     Post =>
       Length (Rebuilt'Result) = Length (V)
       and then (for all K in 1 .. Length (V) =>
                   Model (Rebuilt'Result) (K)
                   = Model (V) (Length (V) + 1 - K));
end Reversals;
