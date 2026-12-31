with System;

package body FS_Codecs.SIMD_CPU
  with SPARK_Mode
is
   function Supports (Feature : System.Address) return Integer
   with
     Import,
     Convention    => Intrinsic,
     External_Name => "__builtin_cpu_supports";

   function Has_SSE41 return Boolean with SPARK_Mode => Off is
   begin
      return
        Supports (String'("sse4.1" & ASCII.NUL)'Address) /= 0
        and then Supports (String'("ssse3" & ASCII.NUL)'Address) /= 0;
   end Has_SSE41;

   --  GCC tests CPU and OS support for YMM registers at startup.
   function Has_AVX2 return Boolean with SPARK_Mode => Off is
   begin
      return Supports (String'("avx2" & ASCII.NUL)'Address) /= 0;
   end Has_AVX2;
end FS_Codecs.SIMD_CPU;
