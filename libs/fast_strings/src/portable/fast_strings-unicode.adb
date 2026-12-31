with FS_Codecs; use FS_Codecs;
with FS_Codecs.Scalar_Codec;

package body Fast_Strings.Unicode
  with SPARK_Mode
is
   procedure To_UTF16
     (Source  : String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean) is
   begin
      Scalar_Codec.To_UTF16 (Source, Target, Written, Success);
   end To_UTF16;

   procedure To_UTF8
     (Source  : Wide_String;
      Target  : in out String;
      Written : out Natural;
      Success : out Boolean) is
   begin
      Scalar_Codec.To_UTF8 (Source, Target, Written, Success);
   end To_UTF8;

end Fast_Strings.Unicode;
