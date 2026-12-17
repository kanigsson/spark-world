package Vectors
  with SPARK_Mode, Pure, Always_Terminates
is
   Capacity : constant := 100;
   type Vector is private;

   function Model (V : Vector) return String
   with
     Ghost,
     Post => Model'Result'First = 1 and Model'Result'Length <= Capacity;

   function Append (Before : String; X : Character) return String
   is (Before & X)
   with Ghost, Pre => Before'First = 1 and Before'Length < Capacity;

   function Is_Append
     (Before : String; X : Character; After : String) return Boolean
   is (After'Length = Before'Length + 1
       and then (for all I in Before'Range => Before (I) = After (I))
       and then After (After'Last) = X)
   with
     Ghost,
     Pre => Before'First = 1 and Before'Length < Capacity and After'First = 1;

   function Empty return Vector
   with Post => Model (Empty'Result) = "";

   function Length (V : Vector) return Natural
   with Post => Length'Result = Model (V)'Length;

   function Element (V : Vector; I : Positive) return Character
   with Pre => I <= Length (V), Post => Element'Result = Model (V) (I);

   procedure Push (V : in out Vector; X : Character)
   with
     Pre  => Length (V) < Capacity,
     Post => Model (V) = Append (Model (V)'Old, X);

   procedure Pop (V : in out Vector)
   with
     Pre  => Length (V) > 0,
     Post => Model (V) = Model (V'Old) (1 .. Length (V'Old) - 1);
private
   type Vector is record
      Data : String (1 .. Capacity) := [others => ' '];
      N    : Natural range 0 .. Capacity := 0;
   end record;
   function Model (V : Vector) return String
   is (V.Data (1 .. V.N));
end Vectors;
