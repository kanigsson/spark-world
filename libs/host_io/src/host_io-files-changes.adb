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
end Host_IO.Files.Changes;
