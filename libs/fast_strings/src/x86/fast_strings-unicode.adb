with FS_Codecs; use FS_Codecs;
with FS_Codecs.Scalar_Codec;
with SPARK_SIMD.CPU;
with FS_Codecs.Unicode_SSE;
with FS_Codecs.Unicode_AVX2;

package body Fast_Strings.Unicode
  with SPARK_Mode
is
   procedure To_UTF16
     (Source  : String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean) is
   begin
      if SPARK_SIMD.CPU.Has_AVX2 then
         Unicode_AVX2.To_UTF16 (Source, Target, Written, Success);
      elsif SPARK_SIMD.CPU.Has_SSE41 then
         Unicode_SSE.To_UTF16 (Source, Target, Written, Success);
      else
         Scalar_Codec.To_UTF16 (Source, Target, Written, Success);
      end if;
   end To_UTF16;

   procedure To_UTF8
     (Source  : Wide_String;
      Target  : in out String;
      Written : out Natural;
      Success : out Boolean) is
   begin
      if SPARK_SIMD.CPU.Has_AVX2 then
         Unicode_AVX2.To_UTF8 (Source, Target, Written, Success);
      elsif SPARK_SIMD.CPU.Has_SSE41 then
         Unicode_SSE.To_UTF8 (Source, Target, Written, Success);
      else
         Scalar_Codec.To_UTF8 (Source, Target, Written, Success);
      end if;
   end To_UTF8;

end Fast_Strings.Unicode;
