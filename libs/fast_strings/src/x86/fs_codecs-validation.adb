with SPARK_SIMD.CPU;
with FS_Codecs.Validation_AVX2;
with FS_Codecs.Validation_SSE;
with FS_Codecs.Portable;

package body FS_Codecs.Validation
  with SPARK_Mode
is
   function Is_UTF8 (S : String) return Boolean
   is (if SPARK_SIMD.CPU.Has_AVX2
       then Validation_AVX2.Is_UTF8 (S)
       elsif SPARK_SIMD.CPU.Has_SSE41
       then Validation_SSE.Is_UTF8 (S)
       else Portable.Is_UTF8 (S));
end FS_Codecs.Validation;
