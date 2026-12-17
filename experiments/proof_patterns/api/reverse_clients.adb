with Reversals; use Reversals;

package body Reverse_Clients
  with SPARK_Mode
is
   procedure Equivalent (Left, Right : String) is null;

   procedure Compare (Input : Vector; A, B : out Vector) is
   begin
      A := Input;
      In_Place (A);
      B := Rebuilt (Input);
   end Compare;
end Reverse_Clients;
