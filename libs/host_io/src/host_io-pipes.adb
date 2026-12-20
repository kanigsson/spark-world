with Host_IO.Linux;

package body Host_IO.Pipes
  with SPARK_Mode
is
   procedure Pair (R, W : Integer; A, B, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_pipe",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Post              =>
       (if Error = 0
        then A >= 3 and then B >= 3 and then A /= B
        else A = -1 and then B = -1);
   procedure Raw_Close (FD : Integer; Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_close",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               => FD >= 0;
   procedure Raw_Read
     (FD       : Integer;
      Buffer   : in out String;
      Size     : Integer;
      N, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_pipe_read",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               =>
       FD >= 0 and then Size = Buffer'Length and then Size > 0,
     Post              =>
       (Static =>
          N in 0 .. Size
          and then (if Error /= 0 then N = 0)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First >= N
                       then Buffer (K) = Buffer'Old (K))));
   procedure Raw_Write
     (FD : Integer; Data : String; Size : Integer; N, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_pipe_write",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               =>
       FD >= 0 and then Size = Data'Length and then Size > 0,
     Post              => N in 0 .. Size and then (if Error /= 0 then N = 0);

   procedure Open
     (Reader, Writer                      : in out Pipe_End;
      Result                              : out Status;
      Nonblocking_Read, Nonblocking_Write : Boolean := False)
   is
      A, B, Error : Integer;
   begin
      Pair
        (Boolean'Pos (Nonblocking_Read),
         Boolean'Pos (Nonblocking_Write),
         A,
         B,
         Error);
      Pipe_Handles.Bind (Reader.Handle, A);
      Reader.Way := Reading;
      Pipe_Handles.Bind (Writer.Handle, B);
      Writer.Way := Writing;
      Result := Linux.Decode (Error);
   end Open;
   procedure Close (Pipe : in out Pipe_End; Result : out Status) is
      Error : Integer;
   begin
      Raw_Close (Number (Pipe), Error);
      Pipe_Handles.Invalidate (Pipe.Handle);
      Result := Linux.Decode (Error);
   end Close;
   procedure Read
     (Pipe   : Pipe_End;
      Buffer : in out String;
      Count  : out Natural;
      Result : out Status)
   is
      N, Error : Integer;
   begin
      Raw_Read (Number (Pipe), Buffer, Buffer'Length, N, Error);
      Count := N;
      Result :=
        (if Error in 4 | 11
         then Would_Block
         elsif Error /= 0
         then IO_Error
         elsif N = 0
         then End_Of_Input
         else Ok);
   end Read;
   procedure Write
     (Pipe : Pipe_End; Data : String; Count : out Natural; Result : out Status)
   is
      N, Error : Integer;
   begin
      Raw_Write (Number (Pipe), Data, Data'Length, N, Error);
      Count := N;
      Result :=
        (if Error in 4 | 11
         then Would_Block
         elsif Error = 32
         then Broken_Pipe
         elsif N = 0
         then IO_Error
         else Ok);
   end Write;
end Host_IO.Pipes;
