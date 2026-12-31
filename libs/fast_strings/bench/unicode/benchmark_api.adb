with FS_Codecs.Validation_SSE;
with FS_Codecs.Portable;
with Fast_Strings;
with Fast_Strings.Unicode;

package body Benchmark_API is
   function Valid (Input : Address; N : Natural) return Integer is
      S : String (1 .. N)
      with Address => Input, Import;
   begin
      return Boolean'Pos (Fast_Strings.Is_UTF8 (S));
   end Valid;
   function SSE_Valid (Input : Address; N : Natural) return Integer is
      S : String (1 .. N)
      with Address => Input, Import;
   begin
      return Boolean'Pos (FS_Codecs.Validation_SSE.Is_UTF8 (S));
   end SSE_Valid;
   function Portable (Input : Address; N : Natural) return Integer is
      S : String (1 .. N)
      with Address => Input, Import;
   begin
      return Boolean'Pos (FS_Codecs.Portable.Is_UTF8 (S));
   end Portable;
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
      Fast_Strings.Unicode.To_UTF16 (S, T, Count, OK);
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
      Fast_Strings.Unicode.To_UTF8 (S, T, Count, OK);
      return (if OK then Count else 0);
   end Encode;
end Benchmark_API;
