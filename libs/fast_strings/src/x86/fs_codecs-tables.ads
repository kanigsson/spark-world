with FS_Codecs.Layouts; use FS_Codecs.Layouts;

--  Elaboration precedes CPU dispatch. Build the tables in a baseline
--  unit, even when the conversion loops require SSE4.1.

package FS_Codecs.Tables
  with SPARK_Mode, Always_Terminates
is
   Decode : constant Decoder := Build;
   Two    : constant Encoder := Build (True);
   Three  : constant Encoder := Build (False);
end FS_Codecs.Tables;
