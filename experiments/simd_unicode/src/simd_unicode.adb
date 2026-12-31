with SIMD_CPU;
with Unicode_SSE;
with Unicode_AVX2;

package body SIMD_Unicode
  with SPARK_Mode
is
   function Is_UTF8 (Source : String) return Boolean
   is (if SIMD_CPU.Has_AVX2
       then Unicode_AVX2.Is_UTF8 (Source)
       else Unicode_SSE.Is_UTF8 (Source));

   procedure To_UTF16
     (Source  : String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean) is
   begin
      if SIMD_CPU.Has_AVX2 then
         Unicode_AVX2.To_UTF16 (Source, Target, Written, Success);
      else
         Unicode_SSE.To_UTF16 (Source, Target, Written, Success);
      end if;
   end To_UTF16;

   procedure To_UTF8
     (Source  : Wide_String;
      Target  : in out String;
      Written : out Natural;
      Success : out Boolean) is
   begin
      if SIMD_CPU.Has_AVX2 then
         Unicode_AVX2.To_UTF8 (Source, Target, Written, Success);
      else
         Unicode_SSE.To_UTF8 (Source, Target, Written, Success);
      end if;
   end To_UTF8;

end SIMD_Unicode;
