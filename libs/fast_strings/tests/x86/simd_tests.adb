with SPARK_SIMD.CPU;
with Window_Checks;
with Test_Checks; use Test_Checks;

procedure SIMD_Tests is
begin
   if SPARK_SIMD.CPU.Has_SSE41 then
      Start ("Fast_Strings window masks", Stop_On_Fail => True);
      Window_Checks;
      Report;
   end if;
end SIMD_Tests;
