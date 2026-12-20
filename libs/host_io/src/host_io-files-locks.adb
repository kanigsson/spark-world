with Host_IO.Linux;

package body Host_IO.Files.Locks
  with SPARK_Mode
is
   procedure Raw_Open
     (Path : String; Length, Exclusive : Integer; FD, Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_lock_open",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               =>
       Valid_Name (Path)
       and then Length = Path'Length
       and then Exclusive in 0 .. 1,
     Post              => (if Error = 0 then FD >= 3 else FD = -1);
   procedure Raw_Lock (FD, Exclusive, Wait : Integer; Error : out Integer)
   with
     Import,
     Convention        => C,
     External_Name     => "host_lock",
     Global            => (In_Out => Byte_IO.Streams),
     Always_Terminates => False,
     Pre               =>
       FD >= 0 and then Exclusive in 0 .. 1 and then Wait in 0 .. 1;
   procedure Acquire
     (L      : in out Lock;
      Path   : String;
      How    : Lock_Mode;
      Result : out Status;
      Wait   : Boolean := False)
   is
      FD, Error : Integer;
      Closing   : Status;
   begin
      if not Valid_Name (Path) then
         Result := Invalid_Name;
         return;
      end if;
      Raw_Open (Path, Path'Length, Lock_Mode'Pos (How), FD, Error);
      Result := Linux.Decode (Error);
      if Result /= Ok then
         return;
      end if;
      Handles.Bind (L.Resource.Handle, FD);
      L.Resource.How := (if How = Shared then Read_Only else Read_Write);
      Raw_Lock
        (Handles.Value (L.Resource.Handle),
         Lock_Mode'Pos (How),
         Boolean'Pos (Wait),
         Error);
      if Error = 0 then
         L.How := How;
      else
         Close (L.Resource, Closing);
         Result :=
           (if Closing /= Ok
            then IO_Error
            elsif not Wait and then Error = 11
            then Would_Block
            else Linux.Decode (Error));
      end if;
   end Acquire;
   procedure Release (L : in out Lock; Result : out Status) is
   begin
      Close (L.Resource, Result);
   end Release;
end Host_IO.Files.Locks;
