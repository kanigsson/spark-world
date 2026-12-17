with Vectors; use Vectors;

package Reverse_Clients
  with SPARK_Mode, Pure, Always_Terminates
is
   procedure Equivalent (Left, Right : String)
   with
     Ghost,
     Pre  =>
       Left'First = 1
       and Left'Length <= Capacity
       and Right'First = 1
       and Right'Length <= Capacity,
     Post =>
       (Left = Right)
       = (Left'Length = Right'Length
          and then (for all K in Left'Range => Left (K) = Right (K)));

   procedure Compare (Input : Vector; A, B : out Vector)
   with Post => Model (A) = Model (B);
end Reverse_Clients;
