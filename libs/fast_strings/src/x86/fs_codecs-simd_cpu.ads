package FS_Codecs.SIMD_CPU
  with Pure, SPARK_Mode, Always_Terminates
is
   function Has_SSE41 return Boolean
   with Inline_Always, Global => null;
   function Has_AVX2 return Boolean
   with Inline_Always, Global => null;
end FS_Codecs.SIMD_CPU;
