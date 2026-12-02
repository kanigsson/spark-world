with SPARK.Containers.Formal.Unbounded_Ordered_Maps;

package Roaring with SPARK_Mode is
   type Value is range 0 .. 2**32 - 1;
   type Count is range 0 .. 2**32;
   type Bitmap is private with
     Default_Initial_Condition => Is_Empty (Bitmap);
   function Is_Empty (B : Bitmap) return Boolean;
   function Contains (B : Bitmap; V : Value) return Boolean;

   procedure Set (B : in out Bitmap; V : Value; Present : Boolean := True)
     with Post => Contains (B, V) = Present and then
       (for all X in Value =>
          (if X /= V then Contains (B, X) = Contains (B'Old, X)));

private
   subtype Block_Key is Natural range 0 .. 2**24 - 1;
   subtype Slot is Natural range 0 .. 255;
   type Block is array (Slot) of Boolean with Pack;
   Empty_Block : constant Block := [others => False];
   package Directory is new SPARK.Containers.Formal.Unbounded_Ordered_Maps
     (Block_Key, Block);
   type Bitmap is record
      Data : Directory.Map;
   end record;
   function Get (B : Bitmap; K : Block_Key) return Block is
     (if Directory.Contains (B.Data, K) then Directory.Element (B.Data, K)
      else Empty_Block);
   function Contains (B : Bitmap; V : Value) return Boolean is
     (Get (B, Block_Key (V / 256)) (Slot (V mod 256)));
   function Is_Empty (B : Bitmap) return Boolean is (Directory.Is_Empty (B.Data));
end Roaring;
