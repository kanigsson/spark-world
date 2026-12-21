private with Host_IO_Owners;
with Byte_IO;

package Host_IO.Files
  with SPARK_Mode
is
   type Mode is (Read_Only, Write_Only, Read_Write);
   type File is limited private
   with
     Default_Initial_Condition => Reclaimed (File),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");

   function Reclaimed (F : File) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");

   function Access_Mode (F : File) return Mode
   with Global => null, Pre => not Reclaimed (F);

   --  Open existing files without truncation or following a final symlink.
   procedure Open
     (F : in out File; Path : String; How : Mode; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (F),
     Post   =>
       Reclaimed (F) = (Result /= Ok)
       and then (if Result = Ok then Access_Mode (F) = How)
       and then (Result = Invalid_Name) = (not Valid_Name (Path));

   --  Exclusive creation. Existing names are never overwritten.
   procedure Create (F : in out File; Path : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (F),
     Post   =>
       Reclaimed (F) = (Result /= Ok)
       and then (if Result = Ok then Access_Mode (F) = Read_Write)
       and then (Result = Invalid_Name) = (not Valid_Name (Path));

   --  Anonymous read/write storage in Directory. Close discards it.
   procedure Temporary
     (F : in out File; Directory : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (F),
     Post   =>
       Reclaimed (F) = (Result /= Ok)
       and then (if Result = Ok then Access_Mode (F) = Read_Write)
       and then (Result = Invalid_Name) = (not Valid_Name (Directory));

   procedure Close (F : in out File; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (F),
     Post   => Reclaimed (F);

   function Readable (F : File) return Boolean
   is (not Reclaimed (F) and then Access_Mode (F) /= Write_Only);
   function Writable (F : File) return Boolean
   is (not Reclaimed (F) and then Access_Mode (F) /= Read_Only);

   procedure Watch (F : File; Way : Direction; Item : out Poll_Request)
   with
     Global => null,
     Pre    => (if Way = Reading then Readable (F) else Writable (F)),
     Post   => Selected (Item);

   --  Append through Target, measured from the start of Buffer.
   procedure Read_Some
     (F      : File;
      Buffer : in out String;
      Used   : in out Natural;
      Target : Positive;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       Readable (F) and then Used < Target and then Target <= Buffer'Length,
     Post   =>
       (Static =>
          Result in Ok | End_Of_Input | IO_Error
          and then Used in Used'Old .. Target
          and then (Result = Ok) = (Used > Used'Old)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First < Used'Old
                         or else K - Buffer'First >= Used
                       then Buffer (K) = Buffer'Old (K))));
   procedure Read_Exact
     (F      : File;
      Buffer : in out String;
      Used   : in out Natural;
      Target : Natural;
      Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       Readable (F) and then Used <= Target and then Target <= Buffer'Length,
     Post   =>
       (Static =>
          Result in Ok | End_Of_Input | IO_Error
          and then Used in Used'Old .. Target
          and then (Result = Ok) = (Used = Target)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First < Used'Old
                         or else K - Buffer'First >= Used
                       then Buffer (K) = Buffer'Old (K))));
   procedure Write_Some
     (F : File; Data : String; Sent : out Natural; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Writable (F) and then Data'Length > 0,
     Post   =>
       Result in Ok | Broken_Pipe | IO_Error
       and then Sent <= Data'Length
       and then (Result = Ok) = (Sent > 0);
   procedure Write_All
     (F : File; Data : String; Sent : out Natural; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Writable (F),
     Post   =>
       Result in Ok | Broken_Pipe | IO_Error
       and then Sent <= Data'Length
       and then (Result = Ok) = (Sent = Data'Length);
   subtype Offset is Long_Long_Integer range 0 .. Long_Long_Integer'Last;
   --  Absolute byte offsets from the start. Size is for regular files.
   procedure Position (F : File; Value : out Offset; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (F),
     Post   => (if Result /= Ok then Value = 0);
   procedure Size (F : File; Value : out Offset; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (F),
     Post   => (if Result /= Ok then Value = 0);
   procedure Seek (F : File; Value : Offset; Result : out Status)
   with Global => (In_Out => Byte_IO.Streams), Pre => not Reclaimed (F);

private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   function Decode (S : Byte_IO.Read_Status) return Status
   is (case S is
         when Byte_IO.Progress     => Ok,
         when Byte_IO.End_Of_Input => End_Of_Input,
         when Byte_IO.Read_Error   => IO_Error);
   function Decode (S : Byte_IO.Write_Status) return Status
   is (case S is
         when Byte_IO.Complete    => Ok,
         when Byte_IO.Broken_Pipe => Broken_Pipe,
         when Byte_IO.Write_Error => IO_Error);
   subtype Descriptor is Integer range -1 .. Integer'Last;
   package Handles is new Host_IO_Owners (Descriptor, -1);
   type File is limited record
      Handle : Handles.Owner;
      How    : Mode := Read_Only;
   end record;
   function Reclaimed (F : File) return Boolean
   is (Handles.Released (F.Handle));
   function Access_Mode (F : File) return Mode
   is (F.How);
end Host_IO.Files;
