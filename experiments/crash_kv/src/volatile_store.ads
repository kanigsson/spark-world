with KV_Model; use KV_Model;

package Volatile_Store
  with SPARK_Mode
is
   procedure Put (M : in out Map; K : Key; V : Value)
   with Post => M = Updated (M'Old, K, V);
end Volatile_Store;
