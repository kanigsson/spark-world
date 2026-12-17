with Vectors; use Vectors;

package Capacity_Clients
  with SPARK_Mode, Pure, Always_Terminates
is
   function Filled (Before : String; X : Character) return String
   is (Before & String'[1 .. Capacity - Before'Length => X])
   with Ghost, Pre => Before'First = 1 and Before'Length <= Capacity;

   procedure Equivalent
     (Before, After : String; X : Character; Accepted : Boolean)
   with
     Ghost,
     Pre  =>
       Before'First = 1
       and Before'Length <= Capacity
       and After'First = 1
       and After'Length <= Capacity,
     Post =>
       (Accepted = (Before'Length < Capacity)
        and then (if Accepted
                  then After = Append (Before, X)
                  else After = Before))
       = (if Before'Length < Capacity
          then Accepted and After = Append (Before, X)
          else not Accepted and After = Before);

   procedure Compare
     (Input : Vector; X : Character; A, B : out Vector; Accepted : out Boolean)
   with
     Post =>
       Model (A) = Model (B)
       and then Accepted = (Length (Input) < Capacity)
       and then (if Accepted
                 then Model (A) = Append (Model (Input), X)
                 else Model (A) = Model (Input));

   procedure Guarded (V : in out Vector; X : Character; Accepted : out Boolean)
   with Post => not Accepted and Model (V) = Filled (Model (V'Old), X);

   procedure Reported
     (V : in out Vector; X : Character; Accepted : out Boolean)
   with Post => not Accepted and Model (V) = Filled (Model (V'Old), X);
end Capacity_Clients;
