package SPARK_SIMD.CPU
  with Pure, SPARK_Mode, Always_Terminates
is
   --  Both SSSE3 and SSE4.1 are needed by the SSE package.
   function Has_SSE41 return Boolean
   with Inline_Always, Global => null;

   --  Includes operating system support for YMM state.
   function Has_AVX2 return Boolean
   with Inline_Always, Global => null;
end SPARK_SIMD.CPU;
