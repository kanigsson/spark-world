private with Host_IO_Owners;
with Byte_IO;
with Host_IO.Metadata;

package Host_IO.Directories
  with SPARK_Mode
is
   type Cursor is limited private
   with
     Default_Initial_Condition => Reclaimed (Cursor),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");
   function Reclaimed (D : Cursor) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");
   procedure Open (D : in out Cursor; Path : String; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (D),
     Post   =>
       Reclaimed (D) = (Result /= Ok)
       and then Result /= Stopped
       and then (Result = Invalid_Name) = (not Valid_Name (Path));
   procedure Close (D : in out Cursor; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (D),
     Post   => Reclaimed (D) and then Result /= Stopped;

   Max_Name : constant := 4095;
   function Visible (Name : String; Include_Hidden : Boolean) return Boolean
   is (Name'Length > 0
       and then Name /= "."
       and then Name /= ".."
       and then (Include_Hidden or else Name (Name'First) /= '.'));

   --  No_Space consumes the entry and returns its required length.
   procedure Next
     (D              : Cursor;
      Include_Hidden : Boolean;
      Name           : in out String;
      Length         : out Natural;
      Result         : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (D),
     Post   =>
       (Static =>
          Length <= Max_Name
          and then Result in Ok | End_Of_Input | No_Space | IO_Error
          and then (if Result = Ok
                    then
                      Length in 1 .. Name'Length
                      and then Visible
                                 (Fast_Strings.Buffers.Slice (Name, 0, Length),
                                  Include_Hidden)
                    else
                      Name = Name'Old
                      and then (if Result = No_Space
                                then Length > Name'Length
                                else Length = 0)));

   subtype Depth is Positive range 1 .. 64;
   --  Visit direct children at level 1. Do not follow links. Stop is a
   --  normal early return. Callbacks must not propagate exceptions.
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
   with
     Post => Visited <= Limit and then (if Result = Stopped then Visited > 0);
private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   package Handles is new Host_IO_Owners (Long_Long_Integer, 0);
   type Cursor is limited record
      Handle : Handles.Owner;
   end record;
   function Reclaimed (D : Cursor) return Boolean
   is (Handles.Released (D.Handle));
end Host_IO.Directories;
