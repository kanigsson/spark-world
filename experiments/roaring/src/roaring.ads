with SPARK.Big_Integers;
with SPARK.Containers.Functional.Sets;
with SPARK.Containers.Formal.Unbounded_Ordered_Maps;

package Roaring
  with SPARK_Mode
is
   type Value is range 0 .. 2**32 - 1;
   type Count is range 0 .. 2**32;
   type Bitmap is private with Default_Initial_Condition => Is_Empty (Bitmap);
   function Contains (B : Bitmap; V : Value) return Boolean;
   function Is_Empty (B : Bitmap) return Boolean
   with Post => Is_Empty'Result = (for all V in Value => not Contains (B, V));

   package Sets is new SPARK.Containers.Functional.Sets (Value);
   function Model (B : Bitmap) return Sets.Set
   with
     Ghost,
     Post =>
       (for all V in Value =>
          Sets.Contains (Model'Result, V) = Contains (B, V));
   package Big is new SPARK.Big_Integers.Signed_Conversions (Count);
   use type SPARK.Big_Integers.Big_Integer;
   function Cardinality (B : Bitmap) return Count
   with
     Post => Big.To_Big_Integer (Cardinality'Result) = Sets.Length (Model (B));

   procedure Set (B : in out Bitmap; V : Value; Present : Boolean := True)
   with
     Post =>
       Contains (B, V) = Present
       and then (for all X in Value =>
                   (if X /= V then Contains (B, X) = Contains (B'Old, X)));

   type Operation is (Union, Intersection, Difference, Symmetric_Difference);
   function Apply (Op : Operation; L, R : Boolean) return Boolean
   is (case Op is
         when Union                => L or R,
         when Intersection         => L and R,
         when Difference           => L and not R,
         when Symmetric_Difference => L xor R);
   function Combine (Left, Right : Bitmap; Op : Operation) return Bitmap
   with
     Post =>
       (for all V in Value =>
          Contains (Combine'Result, V)
          = Apply (Op, Contains (Left, V), Contains (Right, V)));

private
   subtype Block_Key is Natural range 0 .. 2**24 - 1;
   subtype Slot is Natural range 0 .. 255;
   type Block is array (Slot) of Boolean with Pack;
   Empty_Block : constant Block := [others => False];
   package Directory is new
     SPARK.Containers.Formal.Unbounded_Ordered_Maps (Block_Key, Block);
   type Bitmap is record
      Data : Directory.Map;
   end record;
   function Get (B : Bitmap; K : Block_Key) return Block
   is (if Directory.Contains (B.Data, K)
       then Directory.Element (B.Data, K)
       else Empty_Block);
   function Contains (B : Bitmap; V : Value) return Boolean
   is (Get (B, Block_Key (V / 256)) (Slot (V mod 256)));
   End_Key     : constant := 2**24;
   subtype Position is Natural range 0 .. End_Key;
   function Key_Of (B : Bitmap; C : Directory.Cursor) return Position
   is (if Directory.Has_Element (B.Data, C)
       then Directory.Key (B.Data, C)
       else End_Key);

   function Seek (B : Bitmap; From : Position) return Directory.Cursor
   with
     Post =>
       Key_Of (B, Seek'Result) >= From
       and then (for all J in From .. Key_Of (B, Seek'Result) - 1 =>
                   Get (B, J) = Empty_Block);

   function Following
     (B : Bitmap; C : Directory.Cursor) return Directory.Cursor
   with
     Pre  => Key_Of (B, C) < End_Key,
     Post =>
       Key_Of (B, Following'Result) > Key_Of (B, C)
       and then (for all J in
                   Key_Of (B, C) + 1 .. Key_Of (B, Following'Result) - 1 =>
                   Get (B, J) = Empty_Block);

   function Next_Block (B : Bitmap; From : Position) return Position
   with
     Post =>
       Next_Block'Result >= From
       and then (for all J in From .. Next_Block'Result - 1 =>
                   Get (B, J) = Empty_Block);
   procedure Move (Target, Source : in out Bitmap)
   with
     Post =>
       (for all V in Value => Contains (Target, V) = Contains (Source'Old, V));
   procedure Put (B : in out Bitmap; K : Block_Key; Bits : Block)
   with
     Post =>
       Get (B, K) = Bits
       and then (for all J in Block_Key =>
                   (if J /= K then Get (B, J) = Get (B'Old, J)));
end Roaring;
