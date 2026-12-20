private with Host_IO.Owners;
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

   procedure Close (F : in out File; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (F),
     Post   => Reclaimed (F);

private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   subtype Descriptor is Integer range -1 .. Integer'Last;
   package Handles is new Owners (Descriptor, -1);
   type File is limited record
      Handle : Handles.Owner;
      How    : Mode := Read_Only;
   end record;
   function Reclaimed (F : File) return Boolean
   is (Handles.Released (F.Handle));
   function Access_Mode (F : File) return Mode
   is (F.How);
end Host_IO.Files;
