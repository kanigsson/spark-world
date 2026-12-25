--  Shared worker for the timing and allocation measurements. Each
--  invocation owns one compiled pattern for the lifetime of the process.

package Benchmark_Calls is
   procedure Initialize;
   procedure Check;
   procedure Install
   with Convention => C;
   procedure Search
   with Convention => C;
   procedure Compile
   with Convention => C;
   function Records return Natural;
   function Bytes return Natural;
   function Hits return Natural;
   function Object_Bytes return Natural;
end Benchmark_Calls;
