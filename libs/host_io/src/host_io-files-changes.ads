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

   --  Stage at most Limit bytes. Published records the result of linking
   --  the completed file, even if the final close reports a delayed error.
   procedure Copy
     (Source, Destination : String;
      Limit               : Offset;
      Written             : out Offset;
      Published           : out Boolean;
      Result              : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   =>
       Written <= Limit
       and then (if Result = Ok then Published)
       and then (if not Valid_Name (Source)
                   or else not Valid_Name (Destination)
                 then
                   Result = Invalid_Name
                   and then Written = 0
                   and then not Published);
end Host_IO.Files.Changes;
