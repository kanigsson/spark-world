package Rings
  with SPARK_Mode
is
   Capacity : constant := 2;
   subtype Item is Natural range 0 .. 2;
   subtype Count is Natural range 0 .. Capacity;
   type Queue is private;
   function Length (Q : Queue) return Count;
   function Empty return Queue
   with Post => Length (Empty'Result) = 0;
   procedure Push (Q : in out Queue; V : Item)
   with Pre => Length (Q) < Capacity, Post => Length (Q) = Length (Q'Old) + 1;
   procedure Pop (Q : in out Queue)
   with Pre => Length (Q) > 0, Post => Length (Q) = Length (Q'Old) - 1;
   procedure Clear (Q : in out Queue)
   with Post => Length (Q) = 0;
   function Model_First (Q : Queue) return Item;
   function First (Q : Queue) return Item
   with Pre => Length (Q) > 0, Post => First'Result = Model_First (Q);
private
   function Sound (Q : Queue) return Boolean;
   subtype Slot is Natural range 0 .. Capacity - 1;
   type Buffer is array (Slot) of Item;
   type Queue is record
      Data     : Buffer := (others => 0);
      Head     : Slot := 0;
      Used     : Count := 0;
      Expected : Buffer := (others => 0);
   end record
   with Type_Invariant => Sound (Queue);
end Rings;
