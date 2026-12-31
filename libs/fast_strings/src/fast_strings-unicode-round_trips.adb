with FS_Codecs;                        use FS_Codecs;
with FS_Codecs.UTF16_Model.Uniqueness; use FS_Codecs.UTF16_Model.Uniqueness;

package body Fast_Strings.Unicode.Round_Trips
  with SPARK_Mode
is
   procedure From_UTF8
     (Source  : String;
      Via     : in out Wide_String;
      Target  : in out String;
      Written : out Natural;
      Success : out Boolean)
   is
      N  : Natural;
      OK : Boolean;
   begin
      To_UTF16 (Source, Via, N, OK);
      pragma Assert (OK);
      declare
         Units : constant Wide_String := Via (Via'First .. Via'First - 1 + N);
      begin
         UTF16_Model.Preserve (Source, Via, Units, Source'Length, N);
         UTF16_Model.Well_Formed (Source, Units, Source'Length, N);
         To_UTF8 (Units, Target, Written, Success);
         pragma Assert (Success);
         Same_Bytes
           (Units,
            Source,
            Target (Target'First .. Target'First - 1 + Written),
            N,
            Source'Length,
            Written);
      end;
   end From_UTF8;

   procedure From_UTF16
     (Source  : Wide_String;
      Via     : in out String;
      Target  : in out Wide_String;
      Written : out Natural;
      Success : out Boolean)
   is
      N  : Natural;
      OK : Boolean;
   begin
      To_UTF8 (Source, Via, N, OK);
      pragma Assert (OK);
      declare
         Bytes : constant String := Via (Via'First .. Via'First - 1 + N);
      begin
         To_UTF16 (Bytes, Target, Written, Success);
         pragma Assert (Success);
         Same_Units (Bytes, Source, Target, N, Source'Length, Written);
      end;
   end From_UTF16;
end Fast_Strings.Unicode.Round_Trips;
