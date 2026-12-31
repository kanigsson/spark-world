with SPARK_SIMD.CPU;

with FS_Codecs.UTF8_Model;

--  Compile the same algorithms for both targets. The public dispatcher
--  establishes the feature precondition. Keep these calls out of line
--  so AVX instructions cannot leak into baseline code.

generic
   Use_AVX2 : Boolean;
package FS_Codecs.Validation_Backend with Pure, SPARK_Mode, Always_Terminates
is
   function Is_UTF8 (Source : String) return Boolean
   with
     No_Inline,
     Pre  =>
       (if Use_AVX2
        then SPARK_SIMD.CPU.Has_AVX2
        else SPARK_SIMD.CPU.Has_SSE41),
     Post => Is_UTF8'Result = UTF8_Model.Valid (Source);

end FS_Codecs.Validation_Backend;
