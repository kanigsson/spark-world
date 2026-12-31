with SPARK_SIMD.CPU;
with FS_Codecs.UTF8_Blocks;

--  Scan carries validation state across full blocks. Inspect checks
--  one decoder window starting at a known character boundary.

package FS_Codecs.UTF8_Lookup.AVX2
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Prefix is String (1 .. 256);
   function Plain_Prefix (S : Prefix) return Boolean
   with
     Inline_Always,
     Global => null,
     Pre    => SPARK_SIMD.CPU.Has_AVX2,
     Post   =>
       (if Plain_Prefix'Result then (for all C of S => C <= ASCII.DEL));

   procedure Inspect (S : String; Good, Plain : out Boolean)
   with
     Inline_Always,
     Global => null,
     Pre    => SPARK_SIMD.CPU.Has_AVX2 and then S'Length = 64,
     Post   =>
       (Good = Checked (S, 64))
       and (if Plain
            then (for all I in Offset range 0 .. 63 => At_Byte (S, I) = 0));

   procedure Scan (S : String; F : in out Natural; Last, Bad : in out Bytes)
   with
     No_Inline,
     Global => null,
     Pre    =>
       SPARK_SIMD.CPU.Has_AVX2
       and then F <= S'Length
       and then UTF8_Blocks.State (S, Position (F), Last, Bad),
     Post   =>
       F in F'Old .. S'Length
       and then S'Length - F < 64
       and then UTF8_Blocks.State (S, Position (F), Last, Bad);
end FS_Codecs.UTF8_Lookup.AVX2;
