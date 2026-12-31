with Unicode_SSE;
with Fast_Strings;
with SIMD_Unicode;

package body Benchmark_API is
   function Valid (Input : Address; N : Natural) return Integer is
      S : String (1 .. N)
      with Address => Input, Import;
   begin
      return Boolean'Pos (SIMD_Unicode.Is_UTF8 (S));
   end Valid;
   function SSE_Valid (Input : Address; N : Natural) return Integer is
      S : String (1 .. N)
      with Address => Input, Import;
   begin
      return Boolean'Pos (Unicode_SSE.Is_UTF8 (S));
   end SSE_Valid;
   function Fast (Input : Address; N : Natural) return Integer is
      S : String (1 .. N)
      with Address => Input, Import;
   begin
      return Boolean'Pos (Fast_Strings.Is_UTF8 (S));
   end Fast;
   function Decode
     (Input : Address; N : Natural; Output : Address) return Natural
   is
      S     : String (1 .. N)
      with Address => Input, Import;
      T     : Wide_String (1 .. N)
      with Address => Output, Import;
      Count : Natural;
      OK    : Boolean;
   begin
      SIMD_Unicode.To_UTF16 (S, T, Count, OK);
      return (if OK then Count else 0);
   end Decode;
   function Encode
     (Input : Address; N : Natural; Output : Address) return Natural
   is
      S     : Wide_String (1 .. N)
      with Address => Input, Import;
      T     : String (1 .. 3 * N)
      with Address => Output, Import;
      Count : Natural;
      OK    : Boolean;
   begin
      SIMD_Unicode.To_UTF8 (S, T, Count, OK);
      return (if OK then Count else 0);
   end Encode;
end Benchmark_API;
