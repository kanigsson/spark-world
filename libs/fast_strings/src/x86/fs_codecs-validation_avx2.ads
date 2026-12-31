pragma SPARK_Mode (On);
with FS_Codecs.Validation_Backend;

package FS_Codecs.Validation_AVX2 is new
  FS_Codecs.Validation_Backend (Use_AVX2 => True)with Pure;
