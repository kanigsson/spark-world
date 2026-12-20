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

   function Decode (S : Byte_IO.Read_Status) return Status
   is (case S is
         when Byte_IO.Progress     => Ok,
         when Byte_IO.End_Of_Input => End_Of_Input,
         when Byte_IO.Read_Error   => IO_Error);
   function Decode (S : Byte_IO.Write_Status) return Status
   is (case S is
         when Byte_IO.Complete    => Ok,
         when Byte_IO.Broken_Pipe => Broken_Pipe,
         when Byte_IO.Write_Error => IO_Error);
   procedure Read_Some
     (F      : File;
      Buffer : in out String;
      Used   : in out Natural;
      Target : Positive;
      Result : out Status)
   is
      S : Byte_IO.Read_Status;
   begin
      Byte_IO.Read_Some (Handles.Value (F.Handle), Buffer, Used, Target, S);
      Result := Decode (S);
   end Read_Some;
   procedure Read_Exact
     (F      : File;
      Buffer : in out String;
      Used   : in out Natural;
      Target : Natural;
      Result : out Status)
   is
      S : Byte_IO.Read_Status;
   begin
      Byte_IO.Read_Exact (Handles.Value (F.Handle), Buffer, Used, Target, S);
      Result := Decode (S);
   end Read_Exact;
   procedure Write_Some
     (F : File; Data : String; Sent : out Natural; Result : out Status)
   is
      S : Byte_IO.Write_Status;
   begin
      Byte_IO.Write_Some (Handles.Value (F.Handle), Data, Sent, S);
      Result := Decode (S);
   end Write_Some;
   procedure Write_All
     (F : File; Data : String; Sent : out Natural; Result : out Status)
   is
      S : Byte_IO.Write_Status;
   begin
      Byte_IO.Write_All (Handles.Value (F.Handle), Data, Sent, S);
      Result := Decode (S);
   end Write_All;
   type Operation is (Tell, Set, Measure);
   procedure Raw_Offset
     (FD, Op : Integer;
      Value  : Offset;
      Answer : out Offset;
      Error  : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_offset",
     Always_Terminates => False,
     Global            => (In_Out => Byte_IO.Streams),
     Pre               => FD >= 0 and then Op in 0 .. 2,
     Post              => (if Error /= 0 then Answer = 0);
   procedure Position (F : File; Value : out Offset; Result : out Status) is
      Error : Integer;

   begin
      Raw_Offset
        (Handles.Value (F.Handle), Operation'Pos (Tell), 0, Value, Error);
      Result := Linux.Decode (Error);

   end Position;
   procedure Size (F : File; Value : out Offset; Result : out Status) is
      Error : Integer;

   begin
      Raw_Offset
        (Handles.Value (F.Handle), Operation'Pos (Measure), 0, Value, Error);
      Result := Linux.Decode (Error);

   end Size;
   procedure Seek (F : File; Value : Offset; Result : out Status) is
      Error  : Integer;
      Actual : Offset;
   begin
      Raw_Offset
        (Handles.Value (F.Handle), Operation'Pos (Set), Value, Actual, Error);
      Result := Linux.Decode (Error);
      if Result = Ok and then Actual /= Value then
         Result := IO_Error;
      end if;
   end Seek;

end Host_IO.Files;
