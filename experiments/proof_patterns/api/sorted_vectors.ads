package Sorted_Vectors
  with SPARK_Mode, Pure, Always_Terminates
is
   Capacity : constant := 100;

   function Sorted (S : String) return Boolean
   is (for all K in S'Range => (if K < S'Last then S (K) <= S (K + 1)))
   with Ghost;

   function Fits (S : String; I : Positive; X : Character) return Boolean
   is (S'Length < Capacity
       and then I - 1 <= S'Length
       and then (I = 1 or else S (I - 1) <= X)
       and then (I > S'Last or else X <= S (I)))
   with Ghost, Pre => S'First = 1;

   function Inserted
     (Before, After : String; I : Positive; X : Character) return Boolean
   is (After'Length = Before'Length + 1
       and then (for all K in After'Range =>
                   After (K)
                   = (if K < I
                      then Before (K)
                      elsif K = I
                      then X
                      else Before (K - 1))))
   with
     Ghost,
     Pre =>
       Before'First = 1
       and After'First = 1
       and Before'Length < Capacity
       and I - 1 <= Before'Length;

   function Deleted (Before, After : String; I : Positive) return Boolean
   is (After'Length = Before'Length - 1
       and then (for all K in After'Range =>
                   After (K) = Before (if K < I then K else K + 1)))
   with
     Ghost,
     Pre =>
       Before'First = 1
       and After'First = 1
       and Before'Length <= Capacity
       and I <= Before'Length;

   type Vector is private
   with Default_Initial_Condition => Contents (Vector) = "";

   function Contents (V : Vector) return String
   with
     Post => Contents'Result'First = 1 and Contents'Result'Length <= Capacity;

   procedure Insert (V : in out Vector; I : Positive; X : Character)
   with
     Pre  => Fits (Contents (V), I, X),
     Post => Inserted (Contents (V)'Old, Contents (V), I, X);

   procedure Delete (V : in out Vector; I : Positive)
   with
     Pre  => I <= Contents (V)'Length,
     Post => Deleted (Contents (V)'Old, Contents (V), I);
private
   type Vector is record
      Data : String (1 .. Capacity) := [others => ' '];
      N    : Natural range 0 .. Capacity := 0;
   end record
   with Type_Invariant => Sorted (Vector.Data (1 .. Vector.N));

   function Contents (V : Vector) return String
   is (V.Data (1 .. V.N));
end Sorted_Vectors;
