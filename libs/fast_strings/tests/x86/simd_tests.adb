with FS_Codecs.SIMD_CPU;
with Vector_Checks;
with Test_Checks; use Test_Checks;

procedure SIMD_Tests is
begin
   if FS_Codecs.SIMD_CPU.Has_SSE41 then
      Start ("Fast_Strings SIMD", Stop_On_Fail => True);
      Vector_Checks;
      Report;
   end if;
end SIMD_Tests;
