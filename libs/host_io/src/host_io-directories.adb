with Host_IO.Linux;
with Fast_Strings.Paths;
with Host_IO.Native_Stat;

package body Host_IO.Directories
  with SPARK_Mode
is
   procedure Raw_Open
     (Parent : Long_Long_Integer;
      Path   : String;
      Length : Integer;
      Handle : out Long_Long_Integer;
      Error  : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "host_opendir",
     Global            => (In_Out => Byte_IO.Streams),
     Pre               => Valid_Name (Path) and then Length = Path'Length,
     Post              => (Error = 0) = (Handle /= 0);
   procedure Raw_Close (Handle : Long_Long_Integer; Error : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "host_closedir",
     Global            => (In_Out => Byte_IO.Streams),
     Pre               => Handle /= 0;
   procedure Raw_Next
     (Handle        : Long_Long_Integer;
      Name          : out String;
      Capacity      : Integer;
      Length, Error : out Integer)
   with
     Import,
     Convention        => C,
     Always_Terminates => False,
     External_Name     => "host_next",
     Global            => (In_Out => Byte_IO.Streams),
     Pre               => Handle /= 0 and then Capacity = Name'Length,
     Post              => Length in 0 .. Capacity;

   procedure Acquire
     (D      : in out Cursor;
      Parent : Long_Long_Integer;
      Path   : String;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (D),
     Post   =>
       Reclaimed (D) = (Result /= Ok)
       and then Result /= Stopped
       and then (Result = Invalid_Name) = (not Valid_Name (Path))
   is
      Handle : Long_Long_Integer;
      Error  : Integer;
   begin
      if not Valid_Name (Path) then
         Result := Invalid_Name;
         return;
      end if;
      Raw_Open (Parent, Path, Path'Length, Handle, Error);
      Handles.Bind (D.Handle, Handle);
      Result := Linux.Decode (Error);
   end Acquire;

   procedure Open (D : in out Cursor; Path : String; Result : out Status) is
   begin
      Acquire (D, 0, Path, Result);
   end Open;

   procedure Close (D : in out Cursor; Result : out Status) is
      Error : Integer;
   begin
      Raw_Close (Handles.Value (D.Handle), Error);
      Handles.Invalidate (D.Handle);
      Result := Linux.Decode (Error);
   end Close;

   procedure Next
     (D              : Cursor;
      Include_Hidden : Boolean;
      Name           : in out String;
      Length         : out Natural;
      Result         : out Status)
   is
      Temp     : String (1 .. Max_Name);
      N, Error : Integer;
   begin
      loop
         Raw_Next (Handles.Value (D.Handle), Temp, Temp'Length, N, Error);
         exit when
           Error /= 0
           or else N = 0
           or else Visible (Temp (1 .. N), Include_Hidden);
      end loop;
      if Error /= 0 or else N = 0 then
         Length := 0;
         Result := (if Error /= 0 then IO_Error else End_Of_Input);
      else
         Deliver (Temp (1 .. N), Name, Length, Result);
      end if;
   end Next;

   procedure Walk
     (Root           : String;
      Levels         : Depth;
      Limit          : Natural;
      Include_Hidden : Boolean;
      Visit          :
        not null access procedure
          (Path  : String;
           Level : Depth;
           Item  : Metadata.Info;
           Stop  : out Boolean);
      Visited        : out Natural;
      Result         : out Status)
   is
      use type Metadata.Kind;
      procedure Descend
        (Parent          : Long_Long_Integer;
         Component, Path : String;
         Level           : Depth;
         Count           : in out Natural;
         Outcome         : out Status)
      with
        Pre                => Level <= Levels and then Count <= Limit,
        Post               =>
          Count in Count'Old .. Limit
          and then (if Outcome = Stopped then Count > Count'Old),
        Subprogram_Variant => (Increases => Level)
      is
         D       : Cursor;
         Item    : Metadata.Info;
         Child   : String (1 .. Max_Name) := [others => ' '];
         N       : Natural;
         Stop    : Boolean;
         Closing : Status;
      begin
         Acquire (D, Parent, Component, Outcome);
         if Outcome /= Ok then
            return;
         end if;
         loop
            pragma
              Loop_Invariant
                (Count in Count'Loop_Entry .. Limit
                   and then not Reclaimed (D));
            Next (D, Include_Hidden, Child, N, Outcome);
            if Outcome = End_Of_Input then
               Outcome := Ok;
               exit;
            end if;
            exit when Outcome /= Ok;
            if Count >= Limit
              or else not Fast_Strings.Paths.Fits (Path, Child (1 .. N))
            then
               Outcome := Limit_Exceeded;
               exit;
            end if;
            Native_Stat.Inspect
              (Handles.Value (D.Handle), Child (1 .. N), False, Item, Outcome);
            exit when Outcome /= Ok;
            declare
               Full : constant String :=
                 Fast_Strings.Paths.Join (Path, Child (1 .. N));
            begin
               Count := Count + 1;
               Visit (Full, Level, Item, Stop);
               if Stop then
                  Outcome := Stopped;
                  exit;
               elsif Item.Form = Metadata.Directory and then Level < Levels
               then
                  Descend
                    (Handles.Value (D.Handle),
                     Child (1 .. N),
                     Full,
                     Level + 1,
                     Count,
                     Outcome);
                  exit when Outcome /= Ok;
               end if;
            end;
         end loop;
         Close (D, Closing);
         pragma Assert (Reclaimed (D));
         if Outcome in Ok | Stopped and then Closing /= Ok then
            Outcome := Closing;
         end if;
      end Descend;
   begin
      Visited := 0;
      Descend (0, Root, Root, 1, Visited, Result);
   end Walk;
end Host_IO.Directories;
