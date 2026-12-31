with Ada.Text_IO;
with AVX2_Checks;
with SPARK_SIMD.CPU;
with Vector_Checks;
with Test_Checks; use Test_Checks;

procedure SIMD_Tests is
begin
   if SPARK_SIMD.CPU.Has_SSE41 then
      Start ("SPARK_SIMD", Stop_On_Fail => True);
      Vector_Checks;
      if SPARK_SIMD.CPU.Has_AVX2 then
         AVX2_Checks;
      else
         Ada.Text_IO.Put_Line ("Skipping AVX2 checks on this CPU");
      end if;
      Report;
   else
      Ada.Text_IO.Put_Line ("Skipping SIMD checks without SSSE3 and SSE4.1");
   end if;
end SIMD_Tests;
