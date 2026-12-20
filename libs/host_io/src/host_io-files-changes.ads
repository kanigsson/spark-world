package Host_IO.Files.Changes
  with SPARK_Mode
is
   procedure Create_Directory (Path : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   => (Result = Invalid_Name) = (not Valid_Name (Path));
   procedure Remove_Directory (Path : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   => (Result = Invalid_Name) = (not Valid_Name (Path));
   procedure Unlink (Path : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   => (Result = Invalid_Name) = (not Valid_Name (Path));
   --  Refuse to replace an existing destination.
   procedure Rename (Source, Destination : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   =>
       (Result = Invalid_Name)
       = (not Valid_Name (Source) or else not Valid_Name (Destination));
end Host_IO.Files.Changes;
