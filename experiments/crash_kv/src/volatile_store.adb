package body Volatile_Store
  with SPARK_Mode
is
   procedure Put (M : in out Map; K : Key; V : Value) is
   begin
      M (K) := V;
   end Put;
end Volatile_Store;
