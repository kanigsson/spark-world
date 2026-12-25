--  Keep the dependency on arbitrary-precision path lengths within
--  a static ghost unit. A direct with in the matcher would cause the
--  binder to elaborate the big integer runtime in executable clients.
with Ada.Numerics.Big_Numbers.Big_Integers;

package Spark_Re_Proof
  with SPARK_Mode, Ghost => Static
is
   package Numbers renames Ada.Numerics.Big_Numbers.Big_Integers;
end Spark_Re_Proof;
