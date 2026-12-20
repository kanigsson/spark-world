package Host_IO.Files.Locks
  with SPARK_Mode
is
   type Lock_Mode is (Shared, Exclusive);
   type Lock is limited private
   with
     Default_Initial_Condition => Reclaimed (Lock),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");
   function Reclaimed (L : Lock) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");
   function Held (L : Lock) return Lock_Mode
   with Global => null, Pre => not Reclaimed (L);
   --  Create the lock file if absent. Keep its name stable across releases.
   procedure Acquire
     (L      : in out Lock;
      Path   : String;
      How    : Lock_Mode;
      Result : out Status;
      Wait   : Boolean := False)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (L),
     Post   =>
       Reclaimed (L) = (Result /= Ok)
       and then (if Result = Ok then Held (L) = How)
       and then (if Result = Would_Block then not Wait)
       and then (if not Valid_Name (Path) then Result = Invalid_Name);
   procedure Release (L : in out Lock; Result : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (L),
     Post   => Reclaimed (L);
private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   type Lock is limited record
      Resource : File;
      How      : Lock_Mode := Shared;
   end record;
   function Reclaimed (L : Lock) return Boolean
   is (Reclaimed (L.Resource));
   function Held (L : Lock) return Lock_Mode
   is (L.How);
end Host_IO.Files.Locks;
