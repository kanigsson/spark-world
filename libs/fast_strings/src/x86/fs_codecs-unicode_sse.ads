pragma SPARK_Mode (On);
with FS_Codecs.Unicode_Backend;

package FS_Codecs.Unicode_SSE is new
  FS_Codecs.Unicode_Backend (Use_AVX2 => False);
