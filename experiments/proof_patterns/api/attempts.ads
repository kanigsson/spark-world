with Vectors; use Vectors;

package Attempts
  with SPARK_Mode, Pure, Always_Terminates
is
   procedure Try_Push
     (V : in out Vector; X : Character; Accepted : out Boolean)
   with
     Post =>
       Accepted = (Length (V'Old) < Capacity)
       and then (if Accepted
                 then Model (V) = Append (Model (V'Old), X)
                 else Model (V) = Model (V'Old));
end Attempts;
