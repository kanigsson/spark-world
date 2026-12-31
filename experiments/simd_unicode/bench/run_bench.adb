with Benchmark_API;

procedure Run_Bench is
   procedure Run
   with Import, Convention => C, External_Name => "run_comparisons";
begin
   Run;
end Run_Bench;
