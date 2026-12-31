with System;

package body SIMD_CPU
  with SPARK_Mode
is
   --  GCC tests CPU and OS support for YMM registers at startup.
   function Has_AVX2 return Boolean with SPARK_Mode => Off is
      function Supports (Feature : System.Address) return Integer
      with
        Import,
        Convention    => Intrinsic,
        External_Name => "__builtin_cpu_supports";
   begin
      return Supports (String'("avx2" & ASCII.NUL)'Address) /= 0;
   end Has_AVX2;
end SIMD_CPU;
