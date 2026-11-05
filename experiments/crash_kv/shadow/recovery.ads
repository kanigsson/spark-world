with Device;   use Device;
with KV_Model; use KV_Model;

package Recovery
  with SPARK_Mode
is
   function Valid (D : Image) return Boolean
   is (D (1) <= 1);
   function Decode (D : Image) return Map
   is (if D (1) = 0 then (D (2), D (3), D (4)) else (D (5), D (6), D (7)));
end Recovery;
