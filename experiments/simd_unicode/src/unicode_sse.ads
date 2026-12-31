pragma SPARK_Mode (On);
with Unicode_Backend;

package Unicode_SSE is new Unicode_Backend (Use_AVX2 => False);
