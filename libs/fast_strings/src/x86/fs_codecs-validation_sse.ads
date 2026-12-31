pragma SPARK_Mode (On);
with FS_Codecs.Validation_Backend;

package FS_Codecs.Validation_SSE is new
  FS_Codecs.Validation_Backend (Use_AVX2 => False)with Pure;
