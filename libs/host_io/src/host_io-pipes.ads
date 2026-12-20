with Byte_IO;

package Host_IO.Pipes
  with SPARK_Mode
is
   --  Set only the ends retained by an event loop to nonblocking.
   procedure Open
     (Reader, Writer                      : in out Pipe_End;
      Result                              : out Status;
      Nonblocking_Read, Nonblocking_Write : Boolean := False)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (Reader) and then Reclaimed (Writer),
     Post   =>
       Reclaimed (Reader) = (Result /= Ok)
       and then Reclaimed (Writer) = (Result /= Ok)
       and then (if Result = Ok
                 then
                   Side (Reader) = Reading and then Side (Writer) = Writing);
   procedure Close (Pipe : in out Pipe_End; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (Pipe),
     Post   => Reclaimed (Pipe);

   procedure Read
     (Pipe   : Pipe_End;
      Buffer : in out String;
      Count  : out Natural;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       not Reclaimed (Pipe)
       and then Side (Pipe) = Reading
       and then Buffer'Length > 0,
     Post   =>
       (Static =>
          Result in Ok | End_Of_Input | Would_Block | IO_Error
          and then Count <= Buffer'Length
          and then (Count > 0) = (Result = Ok)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First >= Count
                       then Buffer (K) = Buffer'Old (K))));
   procedure Write
     (Pipe : Pipe_End; Data : String; Count : out Natural; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       not Reclaimed (Pipe)
       and then Side (Pipe) = Writing
       and then Data'Length > 0,
     Post   =>
       Count <= Data'Length
       and then (Count > 0) = (Result = Ok)
       and then Result in Ok | Would_Block | Broken_Pipe | IO_Error;
end Host_IO.Pipes;
