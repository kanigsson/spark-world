--  With a fixed start, a fixed or uniquely delimited end and
--  fixed-width neighbours, there is only one possible length for a
--  repeated word. Use one loop and check the length separately.
--  Original reconstructs the unmodified tree for the grammar proof.

generic
package Spark_Re_Trees.Counted with SPARK_Mode, Always_Terminates is

   type Limits is private;
   Unrestricted : constant Limits;
   function Allows
     (Guard : Limits; Text : String; Whole : Boolean) return Boolean
   with Global => null, Inline;

   type Change is private;
   function Bounds (How : Change) return Limits
   with Global => null;

   function Original (Nodes : Tree; How : Change) return Tree
   with Ghost => Static;

   function Valid (Nodes : Tree; Root : Live_Node; How : Change) return Boolean
   with
     Ghost => Static,
     Pre   => Tree_Valid (Nodes),
     Post  => (if Valid'Result then Tree_Valid (Original (Nodes, How)));

   procedure Simplify (Nodes : in out Tree; Root : Live_Node; How : out Change)
   with Global => null, Always_Terminates;
   pragma Precondition (Static => Tree_Valid (Nodes));
   pragma
     Postcondition
       (Static =>
          Tree_Valid (Nodes)
          and then Valid (Nodes, Root, How)
          and then Byte_Nodes (Nodes, Root) = Byte_Nodes (Nodes'Old, Root)
          and then Original (Nodes, How).Capacity = Nodes'Old.Capacity
          and then Same_Classes (Original (Nodes, How), Nodes'Old)
          and then (for all J in Live_Node =>
                      Get (Original (Nodes, How), J) = Get (Nodes'Old, J)));

   procedure Lemma_Equivalent
     (Nodes : Tree;
      Root  : Live_Node;
      How   : Change;
      Text  : String;
      Whole : Boolean)
   with
     Ghost  => Static,
     Global => null,
     Pre    => Tree_Valid (Nodes) and then Valid (Nodes, Root, How),
     Post   =>
       Tree_Accepts (Original (Nodes, How), Root, Text, Whole)
       = (Allows (Bounds (How), Text, Whole)
          and then Tree_Accepts (Nodes, Root, Text, Whole));

private
   --  Allow the fixed neighbours plus up to Max_Repetition copies
   --  of a word of at most Max_Repetition bytes.
   subtype Length_Bound is
     Natural range 0 .. Max_Pattern_Length + Max_Repetition**2;
   --  A positive Period requires Length - Low to be a nonnegative
   --  multiple of Period. Otherwise a positive High bounds the run
   --  inclusively. The all-zero value accepts every length.
   --  The guard fits in 64 bits. Four-byte alignment avoids
   --  rounding each sized program up to an eight-byte boundary.
   type Limits is record
      Low, High  : Length_Bound;
      Period     : Natural range 0 .. Max_Repetition;
      --  Zero uses the absolute end. Otherwise the first occurrence
      --  of the byte with position Marker - 1 supplies the boundary.
      Marker     : Natural range 0 .. 256;
      --  An optional prefix before a fixed suffix can be omitted
      --  in a substring search. Its bounds matter for whole input.
      Whole_Only : Boolean;
   end record
   with Pack, Size => 64, Alignment => 4;
   Unrestricted : constant Limits := (0, 0, 0, 0, False);
   function Allows (Guard : Limits; Length : Natural) return Boolean
   is (if Guard.Period = 0
       then Guard.High = 0 or else Length in Guard.Low .. Guard.High
       else
         Length >= Guard.Low
         and then (Guard.Period = 1
                   or else (Length - Guard.Low) mod Guard.Period = 0));
   type Change is record
      Target, Child : Node_Id := 0;
      Low           : Natural range 0 .. Max_Repetition := 0;
      Guard         : Limits := Unrestricted;
   end record;
   function Bounds (How : Change) return Limits
   is (How.Guard);
end Spark_Re_Trees.Counted;
