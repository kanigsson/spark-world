with Vectors; use Vectors;

package Update_Clients
  with SPARK_Mode, Pure, Always_Terminates
is
   -- Quantify over arbitrary candidate results, including wrong lengths.
   procedure Equivalent (Before, After : String; I : Positive; X : Character)
   with
     Ghost,
     Pre  =>
       Before'First = 1
       and Before'Length <= Capacity
       and I <= Before'Length
       and After'First = 1
       and After'Length <= Capacity,
     Post =>
       (After = (Before with delta I => X))
       = (After'Length = Before'Length
          and then (for all K in Before'Range =>
                      After (K) = (if K = I then X else Before (K))));

   procedure Read_Back
     (V : in out Vector; I : Positive; X : Character; Result : out Character)
   with Pre => I <= Length (V), Post => Result = X;

   procedure Preserve (V : in out Vector; I, J : Positive; X : Character)
   with
     Pre  => I <= Length (V) and J <= Length (V) and I /= J,
     Post => J <= Length (V) and then Element (V, J) = Element (V'Old, J);

   procedure Overwrite (V : in out Vector; I : Positive; X, Y : Character)
   with
     Pre  => I <= Length (V),
     Post => Model (V) = (Model (V'Old) with delta I => Y);

   procedure Swap (V : in out Vector; I, J : Positive)
   with
     Pre  => I <= Length (V) and J <= Length (V),
     Post =>
       Length (V) = Length (V'Old)
       and then (for all K in 1 .. Length (V'Old) =>
                   Element (V, K)
                   = Element
                       (V'Old, (if K = I then J elsif K = J then I else K)));

   procedure Fill (V : in out Vector; First, Last : Positive; X : Character)
   with
     Pre  => First <= Last and Last <= Length (V),
     Post =>
       Length (V) = Length (V'Old)
       and then (for all K in 1 .. Length (V'Old) =>
                   Element (V, K)
                   = (if K in First .. Last then X else Element (V'Old, K)));
end Update_Clients;
