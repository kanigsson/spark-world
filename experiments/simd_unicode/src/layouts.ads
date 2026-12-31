with Vectors; use Vectors;

package Layouts
  with SPARK_Mode, Always_Terminates
is
   subtype Key is Natural range 0 .. 4095;
   subtype Pattern is Natural range 0 .. 208;
   type Step is record
      Id    : Pattern;
      Count : Positive range 3 .. 12;
   end record
   with Pack, Size => 16;
   type Index_Table is array (Key) of Step;
   type Masks is array (Pattern) of Bytes;

   --  Bit i is set when byte i ends a character. Invalid keys are
   --  unreachable after validation, but still have bounded entries.
   type Decoder is record
      Lookup : Index_Table;
      Gather : Masks;
   end record;
   function Build return Decoder;

   subtype Pack_Key is Natural range 0 .. 255;
   type Pack_Masks is array (Pack_Key) of Bytes;
   --  Extra bytes beyond one per input word, at most eight on both paths.
   type Counts is array (Pack_Key) of Natural range 0 .. 8;
   type Encoder is record
      Scatter : Pack_Masks;
      Extra   : Counts;
   end record;
   function Build (Pairs : Boolean) return Encoder;
end Layouts;
