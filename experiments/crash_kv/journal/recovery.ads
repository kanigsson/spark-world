with Device;   use Device;
with KV_Model; use KV_Model;

package Recovery
  with SPARK_Mode
is
   function Valid (D : Image) return Boolean
   is (D (1) <= 1 and (if D (1) = 1 then D (2) in Key));
   function Decode (D : Image) return Map
   is ((if D (1) = 1 and D (2) = 1 then D (3) else D (4)),
       (if D (1) = 1 and D (2) = 2 then D (3) else D (5)),
       (if D (1) = 1 and D (2) = 3 then D (3) else D (6)));
end Recovery;
