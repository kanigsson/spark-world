package KV_Model
  with SPARK_Mode
is
   subtype Key is Positive range 1 .. 3;
   subtype Value is Natural range 0 .. 7;
   --  Zero means absent; Put(K, 0) deletes K.
   type Map is array (Key) of Value;
   function Updated (M : Map; K : Key; V : Value) return Map
   is (M'Update (K => V));
end KV_Model;
