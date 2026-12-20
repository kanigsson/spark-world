with Fast_Strings.Paths;
with Host_IO.Linux;

package body Host_IO.Files.Changes
  with SPARK_Mode
is
   type Action is (Make, Remove, Delete);
   procedure Raw_Change
     (Op : Integer; Path : String; Length : Integer; Error : out Integer)
   with
     Import,
     Convention        => C,
     Global            => (In_Out => Byte_IO.Streams),
     External_Name     => "host_change",
     Always_Terminates => False,
     Pre               =>
       Op in 0 .. 2 and then Valid_Name (Path) and then Length = Path'Length;
   procedure Change (Op : Action; Path : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   => (Result = Invalid_Name) = (not Valid_Name (Path))
   is
      Error : Integer;
   begin
      if Valid_Name (Path) then
         Raw_Change (Action'Pos (Op), Path, Path'Length, Error);
         Result := Linux.Decode (Error);
      else
         Result := Invalid_Name;
      end if;
   end Change;

   procedure Create_Directory (Path : String; Result : out Status) is
   begin
      Change (Make, Path, Result);
   end Create_Directory;

   procedure Remove_Directory (Path : String; Result : out Status) is
   begin
      Change (Remove, Path, Result);
   end Remove_Directory;

   procedure Unlink (Path : String; Result : out Status) is
   begin
      Change (Delete, Path, Result);
   end Unlink;

   procedure Raw_Rename
     (Source        : String;
      Source_Length : Integer;
      Destination   : String;
      Dest_Length   : Integer;
      Error         : out Integer)
   with
     Import,
     Convention        => C,
     Global            => (In_Out => Byte_IO.Streams),
     External_Name     => "host_rename",
     Always_Terminates => False,
     Pre               =>
       Valid_Name (Source)
       and then Source_Length = Source'Length
       and then Valid_Name (Destination)
       and then Dest_Length = Destination'Length;

   procedure Rename (Source, Destination : String; Result : out Status) is
      Error : Integer;
   begin
      if Valid_Name (Source) and then Valid_Name (Destination) then
         Raw_Rename
           (Source, Source'Length, Destination, Destination'Length, Error);
         Result := Linux.Decode (Error);
      else
         Result := Invalid_Name;
      end if;
   end Rename;

   procedure Raw_Publish
     (FD          : Integer;
      Destination : String;
      Length      : Integer;
      Error       : out Integer)
   with
     Import,
     Convention        => C,
     Global            => (In_Out => Byte_IO.Streams),
     External_Name     => "host_publish",
     Always_Terminates => False,
     Pre               =>
       FD >= 0
       and then Valid_Name (Destination)
       and then Length = Destination'Length;

   procedure Transfer
     (Input, Output : File;
      Limit         : Offset;
      Written       : out Offset;
      Result        : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Readable (Input) and then Writable (Output),
     Post   => Written <= Limit
   is
      Block      : String (1 .. 65_536) := [others => ' '];
      Used, Sent : Natural;
      Target     : Positive;
   begin
      Written := 0;
      loop
         pragma Loop_Invariant (Written <= Limit);
         pragma Loop_Variant (Increases => Written);
         --  At the limit, distinguish EOF from one byte too many.
         Target :=
           (if Written = Limit
            then 1
            else Positive (Offset'Min (Block'Length, Limit - Written)));
         Used := 0;
         Read_Some (Input, Block, Used, Target, Result);
         if Result = End_Of_Input then
            Result := Ok;
            return;
         elsif Result /= Ok then
            return;
         elsif Offset (Used) > Limit - Written then
            Result := Limit_Exceeded;
            return;
         end if;
         Write_All (Output, Block (1 .. Used), Sent, Result);
         Written := Written + Offset (Sent);
         exit when Result /= Ok;
      end loop;
   end Transfer;

   procedure Copy
     (Source, Destination : String;
      Limit               : Offset;
      Written             : out Offset;
      Published           : out Boolean;
      Result              : out Status)
   is
      Input, Output : File;
      Closing       : Status;
      Error         : Integer;
   begin
      Published := False;
      Written := 0;
      if not Valid_Name (Source) or else not Valid_Name (Destination) then
         Result := Invalid_Name;
         return;
      end if;
      Open (Input, Source, Read_Only, Result);
      if Result /= Ok then
         return;
      end if;
      declare
         Parent : constant String := Fast_Strings.Paths.Dirname (Destination);
      begin
         if Parent = "" then
            Temporary (Output, ".", Result);
         else
            Temporary (Output, Parent, Result);
         end if;
      end;
      if Result = Ok then
         Transfer (Input, Output, Limit, Written, Result);
      end if;
      Close (Input, Closing);
      pragma Assert (Reclaimed (Input));
      if Result = Ok then
         Result := Closing;
      end if;
      if Result = Ok then
         Raw_Publish
           (Handles.Value (Output.Handle),
            Destination,
            Destination'Length,
            Error);
         Result := Linux.Decode (Error);
         Published := Result = Ok;
      end if;
      if not Reclaimed (Output) then
         Close (Output, Closing);
         pragma Assert (Reclaimed (Output));
         if Result = Ok then
            Result := Closing;
         end if;
      end if;
   end Copy;
end Host_IO.Files.Changes;
