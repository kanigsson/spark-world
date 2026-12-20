with Host_IO.Files;
with Host_IO.Linux;
with Host_IO.Metadata; use Host_IO.Metadata;
with Host_IO.Clocks;

package body Host_IO.Native_Stat
  with SPARK_Mode
is
   procedure Raw_Inspect
     (Parent            : Long_Long_Integer;
      Path              : String;
      Length, Follow    : Integer;
      Form, Permissions : out Integer;
      Size, Seconds     : out Long_Long_Integer;
      Nanos, Error      : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "host_inspect",
     Global            => (In_Out => Byte_IO.Streams),
     Pre               =>
       Valid_Name (Path)
       and then Length = Path'Length
       and then Follow in 0 .. 1;

   procedure Inspect
     (Parent       : Long_Long_Integer;
      Path         : String;
      Follow_Links : Boolean;
      Item         : out Info;
      Result       : out Status)
   is
      Form, Permissions, Nanos, Error : Integer;
      Size, Seconds                   : Long_Long_Integer;
   begin
      Item := Unknown;
      if not Valid_Name (Path) then
         Result := Invalid_Name;
         return;
      end if;
      Raw_Inspect
        (Parent,
         Path,
         Path'Length,
         Boolean'Pos (Follow_Links),
         Form,
         Permissions,
         Size,
         Seconds,
         Nanos,
         Error);
      if Error /= 0 then
         Result := Linux.Decode (Error);
      elsif Form not in 0 .. Kind'Pos (Kind'Last)
        or else Permissions not in Permission_Bits
        or else Seconds not in Clocks.Safe_Seconds
        or else Nanos not in Clocks.Nanoseconds
        or else Size not in Files.Offset
      then
         Result := Limit_Exceeded;
      elsif Follow_Links and then Form = Kind'Pos (Symbolic_Link) then
         Result := IO_Error;
      else
         Result := Ok;
         Item :=
           (Kind'Val (Form),
            Permissions,
            Size,
            Clocks.Combine (Seconds, Nanos));
      end if;
   end Inspect;
end Host_IO.Native_Stat;
