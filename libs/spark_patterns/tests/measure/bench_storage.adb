with Benchmark_Calls; use Benchmark_Calls;
with Native_Probe;

procedure Bench_Storage is
   package Probe is new Native_Probe (Object_Bytes, Hits);
   use Probe;
begin
   Initialize;
   Measure ("install", Install'Access);
   Measure ("search", Search'Access);
   --  Same lifetime as a timed compilation, including finalization.
   Measure ("compile", Compile'Access);
end Bench_Storage;
