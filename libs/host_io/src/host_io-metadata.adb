with Host_IO.Native_Stat;

package body Host_IO.Metadata
  with SPARK_Mode
is
   procedure Inspect
     (Path         : String;
      Follow_Links : Boolean;
      Item         : out Info;
      Result       : out Status) is
   begin
      Native_Stat.Inspect (0, Path, Follow_Links, Item, Result);
   end Inspect;
end Host_IO.Metadata;
