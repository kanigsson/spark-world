with Byte_IO;
with Host_IO.Files;
with Civil_Time.Times;

package Host_IO.Metadata
  with SPARK_Mode
is
   type Kind is (Regular_File, Directory, Symbolic_Link, Special);
   subtype Permission_Bits is Natural range 0 .. 8#7777#;
   type Info is record
      Form        : Kind;
      Permissions : Permission_Bits;
      Size        : Files.Offset;
      Modified    : Civil_Time.Times.Milliseconds;
   end record;
   Unknown : constant Info := (Special, 0, 0, 0);
   --  A single observation. Only regular files have a portable byte size.
   --  Modified is signed Unix time. Use Clocks.From_Unix for civil time.
   procedure Inspect
     (Path         : String;
      Follow_Links : Boolean;
      Item         : out Info;
      Result       : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Post   =>
       (Result = Invalid_Name) = (not Valid_Name (Path))
       and then (if Result /= Ok then Item = Unknown)
       and then (if Follow_Links then Item.Form /= Symbolic_Link);
end Host_IO.Metadata;
