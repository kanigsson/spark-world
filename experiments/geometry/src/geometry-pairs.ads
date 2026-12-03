private with Geometry.Ordering;

package Geometry.Pairs
  with SPARK_Mode
is
   type Index_Pair is record
      First, Second : Positive;
   end record;

   function Valid (P : Point_Array; Pair : Index_Pair) return Boolean
   is (Pair.First in P'Range
       and then Pair.Second in P'Range
       and then Pair.First /= Pair.Second);
   --  Name an indexed distance so quantified nearest-pair obligations can
   --  use it without expanding coordinate arithmetic at every instantiation.
   function Distance_At (P : Point_Array; I, J : Positive) return Distance
   is (Squared_Distance (P (I), P (J)))
   with
     Pre      => I in P'Range and then J in P'Range,
     Annotate => (GNATprove, Hide_Info, "Expression_Function_Body");
   function Separation (P : Point_Array; Pair : Index_Pair) return Distance
   is (Distance_At (P, Pair.First, Pair.Second))
   with Pre => Valid (P, Pair);

   package Model
     with Ghost
   is
      function Row_Bound
        (P : Point_Array; U : Positive; Last : Natural; D : Distance)
         return Boolean
      is (for all V in P'First .. Last =>
            (if V /= U then D <= Distance_At (P, U, V)))
      with Pre => U in P'Range and then Last <= P'Last;
      function Prefix_Bound
        (P : Point_Array; Last : Natural; D : Distance) return Boolean
      is (for all U in P'First .. Last => Row_Bound (P, U, P'Last, D))
      with Pre => Last <= P'Last;
   end Model;
   function Is_Closest (P : Point_Array; Pair : Index_Pair) return Boolean
   is (Valid (P, Pair)
       and then Model.Prefix_Bound (P, P'Last, Separation (P, Pair)))
   with Ghost;

   function Reference (P : Point_Array) return Index_Pair
   with Pre => P'Length >= 2, Post => Is_Closest (P, Reference'Result);

   function Closest (P : Point_Array) return Index_Pair
   with Pre => P'Length >= 2, Post => Is_Closest (P, Closest'Result);
private
   use Geometry.Ordering;
   type Box is record
      Left, Right, Bottom, Top : Coordinate;
   end record;
   type Box_Array is array (Positive range <>) of Box;

   procedure Prepare (P : Point_Array; O, R : out Indices; T : out Box_Array)
   with
     Pre  =>
       P'Length > 0
       and then O'First = P'First
       and then O'Last = P'Last
       and then R'First = P'First
       and then R'Last = P'Last
       and then T'First = P'First
       and then T'Last = P'Last,
     Post => Permutation (O, R);
end Geometry.Pairs;
