pragma SPARK_Mode (On);
with FS_Codecs.Unicode_Backend;

package FS_Codecs.Unicode_AVX2 is new
  FS_Codecs.Unicode_Backend (Use_AVX2 => True);
