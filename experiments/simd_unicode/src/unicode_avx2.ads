pragma SPARK_Mode (On);
with Unicode_Backend;

package Unicode_AVX2 is new Unicode_Backend (Use_AVX2 => True);
