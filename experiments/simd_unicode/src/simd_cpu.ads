package SIMD_CPU
  with SPARK_Mode, Always_Terminates
is
   function Has_AVX2 return Boolean
   with Inline_Always, Global => null;
end SIMD_CPU;
