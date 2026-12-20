with Byte_IO;
with Host_IO.Metadata; use Host_IO.Metadata;

private package Host_IO.Native_Stat
  with SPARK_Mode
is
   procedure Inspect
     (Parent       : Long_Long_Integer;
      Path         : String;
      Follow_Links : Boolean;
      Item         : out Info;
      Result       : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   =>
       (Result = Invalid_Name) = (not Valid_Name (Path))
       and then Result /= Stopped
       and then (if Result /= Ok then Item = Unknown)
       and then (if Follow_Links then Item.Form /= Symbolic_Link);
end Host_IO.Native_Stat;
