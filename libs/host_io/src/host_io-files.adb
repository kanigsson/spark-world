with Host_IO.Linux;

package body Host_IO.Files
  with SPARK_Mode
is
   procedure Raw_Open
     (Path : String; Length, Flags : Integer; FD, Error : out Integer)
   with
     Import,
     Always_Terminates => False,
     Convention        => C,
     External_Name     => "host_open",
     Global            => (In_Out => Byte_IO.Streams),
     Pre               =>
       Valid_Name (Path)
       and then Length = Path'Length
       and then Flags in 0 .. 3,
     Post              => (if Error = 0 then FD >= 3 else FD = -1);

   procedure Raw_Close (FD : Integer; Error : out Integer)
   with
     Import,
     Always_Terminates => False,
     Convention        => C,
     External_Name     => "host_close",
     Global            => (In_Out => Byte_IO.Streams),
     Pre               => FD >= 0;

   procedure Acquire
     (F         : in out File;
      Path      : String;
      How       : Mode;
      Exclusive : Boolean;
      Result    : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (F),
     Post   =>
       Reclaimed (F) = (Result /= Ok)
       and then (if Result = Ok then Access_Mode (F) = How)
       and then (Result = Invalid_Name) = (not Valid_Name (Path))
   is
      Error, FD : Integer;
   begin
      if not Valid_Name (Path) then
         Result := Invalid_Name;
         return;
      end if;
      Raw_Open
        (Path,
         Path'Length,
         (if Exclusive then 3 else Mode'Pos (How)),
         FD,
         Error);
      Result := Linux.Decode (Error);
      Handles.Bind (F.Handle, FD);
      F.How := How;
   end Acquire;

   procedure Open
     (F : in out File; Path : String; How : Mode; Result : out Status) is
   begin
      Acquire (F, Path, How, False, Result);
   end Open;

   procedure Create (F : in out File; Path : String; Result : out Status) is
   begin
      Acquire (F, Path, Read_Write, True, Result);
   end Create;

   procedure Close (F : in out File; Result : out Status) is
      Error : Integer;
   begin
      Raw_Close (Handles.Value (F.Handle), Error);
      Handles.Invalidate (F.Handle);
      Result := Linux.Decode (Error);
   end Close;
end Host_IO.Files;
