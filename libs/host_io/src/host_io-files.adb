with Host_IO.Linux;

package body Host_IO.Files
  with SPARK_Mode
is
   procedure Watch (F : File; Way : Direction; Item : out Poll_Request) is
   begin
      Item.FD := Handles.Value (F.Handle);
      Item.Way := Way;
   end Watch;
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
       and then Flags in 0 .. 4,
     Post              => (if Error = 0 then FD >= 3 else FD = -1);

   procedure Raw_Close (FD : Integer; Error : out Integer)
   with
     Import,
     Always_Terminates => False,
     Convention        => C,
     External_Name     => "host_close",
     Global            => (In_Out => Byte_IO.Streams),
     Pre               => FD >= 0;

   type Creation is (Existing, Exclusive, Anonymous);

   procedure Acquire
     (F      : in out File;
      Path   : String;
      How    : Mode;
      Action : Creation;
      Result : out Status)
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
         (case Action is
            when Existing  => Mode'Pos (How),
            when Exclusive => 3,
            when Anonymous => 4),
         FD,
         Error);
      Result := Linux.Decode (Error);
      Handles.Bind (F.Handle, FD);
      F.How := How;
   end Acquire;

   procedure Open
     (F : in out File; Path : String; How : Mode; Result : out Status) is
   begin
      Acquire (F, Path, How, Existing, Result);
   end Open;

   procedure Create (F : in out File; Path : String; Result : out Status) is
   begin
      Acquire (F, Path, Read_Write, Exclusive, Result);
   end Create;

   procedure Temporary
     (F : in out File; Directory : String; Result : out Status) is
   begin
      Acquire (F, Directory, Read_Write, Anonymous, Result);
   end Temporary;

   procedure Close (F : in out File; Result : out Status) is
      Error : Integer;
   begin
      Raw_Close (Handles.Value (F.Handle), Error);
      Handles.Invalidate (F.Handle);
      Result := Linux.Decode (Error);
   end Close;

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
