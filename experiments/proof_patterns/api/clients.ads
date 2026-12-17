with Vectors; use Vectors;

package Clients
  with SPARK_Mode, Pure, Always_Terminates
is
   -- The lemma does not participate in any client proof.
   procedure Equivalent (Before : String; X : Character; After : String)
   with
     Ghost,
     Pre  =>
       Before'First = 1
       and Before'Length < Capacity
       and After'First = 1
       and After'Length <= Capacity,
     Post => (After = Append (Before, X)) = Is_Append (Before, X, After);

   procedure Push_Two (V : in out Vector; X, Y : Character)
   with
     Pre  => Length (V) <= Capacity - 2,
     Post => Model (V) = Append (Append (Model (V)'Old, X), Y);

   procedure Read_Last
     (V : in out Vector; X : Character; Result : out Character)
   with Pre => Length (V) < Capacity, Post => Result = X;

   procedure Preserve (V : in out Vector; I : Positive; X : Character)
   with
     Pre  => I <= Length (V) and Length (V) < Capacity,
     Post => I <= Length (V) and then Element (V, I) = Element (V'Old, I);

   procedure Extend (V : in out Vector; S : String)
   with
     Pre  => S'First = 1 and then S'Length <= Capacity - Length (V),
     Post => Model (V) = Model (V'Old) & S;

   procedure Cancel (V : in out Vector; X : Character)
   with Pre => Length (V) < Capacity, Post => Model (V) = Model (V'Old);

   procedure Build_Both (S : String; X : Character; A, B : out Vector)
   with
     Pre  => S'First = 1 and S'Length < Capacity,
     Post => Model (A) = Model (B) and Model (A) = S & X;

   function Without (S : String; N : Natural; X : Character) return String
   is (if N = 0
       then ""
       elsif S (N) = X
       then Without (S, N - 1, X)
       else Append (Without (S, N - 1, X), S (N)))
   with
     Ghost,
     Pre                => S'First = 1 and N <= S'Length and N <= Capacity,
     Post               =>
       Without'Result'First = 1 and Without'Result'Length <= N,
     Subprogram_Variant => (Decreases => N);

   function Filter (S : String; X : Character) return Vector
   with
     Pre  => S'First = 1 and S'Length <= Capacity,
     Post => Model (Filter'Result) = Without (S, S'Length, X);
end Clients;
