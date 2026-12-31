with System; use System;

package Benchmark_API is
   function Valid (Input : Address; N : Natural) return Integer
   with Export, Convention => C, External_Name => "spark_valid";
   function SSE_Valid (Input : Address; N : Natural) return Integer
   with Export, Convention => C, External_Name => "spark_sse_valid";
   function Portable (Input : Address; N : Natural) return Integer
   with Export, Convention => C, External_Name => "portable_valid";
   function Decode
     (Input : Address; N : Natural; Output : Address) return Natural
   with Export, Convention => C, External_Name => "spark_decode";
   function Encode
     (Input : Address; N : Natural; Output : Address) return Natural
   with Export, Convention => C, External_Name => "spark_encode";
end Benchmark_API;
