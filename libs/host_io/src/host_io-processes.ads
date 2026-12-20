with Host_IO.Process;
with Byte_IO;
private with Host_IO_Owners;

package Host_IO.Processes
  with SPARK_Mode
is
   --  Capacity includes one NUL terminator per entry. The executable is
   --  passed separately and supplies argv[0].
   type Vector (Capacity : Natural) is private
   with Default_Initial_Condition => Used (Vector) = 0;
   function Used (V : Vector) return Natural
   with Global => null, Post => Used'Result <= V.Capacity;
   function Packed (V : Vector) return String
   with
     Ghost  => Static,
     Global => null,
     Post   =>
       Packed'Result'First = 1 and then Packed'Result'Length = Used (V);
   procedure Append (V : in out Vector; Value : String; Result : out Status)
   with
     Global => null,
     Always_Terminates,
     Post   =>
       (Static =>
          Result
          = (if (for some C of Value => C = ASCII.NUL)
             then Invalid_Name
             elsif Value'Length >= V.Capacity - Used (V'Old)
             then No_Space
             else Ok)
          and then (if Result = Ok
                    then
                      Used (V) = Used (V'Old) + Value'Length + 1
                      and then Packed (V) (1 .. Used (V'Old)) = Packed (V'Old)
                      and then Packed (V) (Used (V'Old) + 1 .. Used (V) - 1)
                               = Value
                      and then Packed (V) (Used (V)) = ASCII.NUL
                    else Packed (V) = Packed (V'Old)));

   --  A zero-capacity environment selects inheritance. A positive
   --  capacity with no entries requests an empty environment.
   Inherited : constant Vector (0);
   type Child is limited private
   with
     Default_Initial_Condition => Reclaimed (Child),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");
   function Reclaimed (P : Child) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");

   --  A reclaimed pipe end inherits the corresponding standard stream.
   --  Redirection duplicates the supplied ends in the child only.
   procedure Spawn
     (P           : in out Child;
      Program     : String;
      Args        : Vector;
      Result      : out Status;
      Directory   : String := "";
      Environment : Vector := Inherited;
      New_Group   : Boolean := False)
   with
     Global => (Input => Process.Context, In_Out => Byte_IO.Streams),
     Pre    => Reclaimed (P),
     Post   =>
       Reclaimed (P) = (Result /= Ok)
       and then (if not Valid_Name (Program)
                   or else (Directory /= ""
                            and then not Valid_Name (Directory))
                 then Result = Invalid_Name);
   procedure Spawn
     (P                     : in out Child;
      Program               : String;
      Args                  : Vector;
      Input, Output, Errors : Pipe_End;
      Result                : out Status;
      Directory             : String := "";
      Environment           : Vector := Inherited;
      New_Group             : Boolean := False)
   with
     Global => (Input => Process.Context, In_Out => Byte_IO.Streams),
     Pre    =>
       Reclaimed (P)
       and then (Reclaimed (Input) or else Side (Input) = Reading)
       and then (Reclaimed (Output) or else Side (Output) = Writing)
       and then (Reclaimed (Errors) or else Side (Errors) = Writing),
     Post   =>
       Reclaimed (P) = (Result /= Ok)
       and then (if not Valid_Name (Program)
                   or else (Directory /= ""
                            and then not Valid_Name (Directory))
                 then Result = Invalid_Name);

   type Child_State is (Running, Exited, Signalled, Lost);
   type Outcome is record
      State : Child_State := Lost;
      Code  : Natural := 0;
   end record;
   --  Only a running child still needs a wait. Lost means the OS could
   --  no longer supply a wait status for this child.
   procedure Wait
     (P : in out Child; Finish : out Outcome; Blocking : Boolean := True)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    => not Reclaimed (P),
     Post   =>
       Reclaimed (P) = (Finish.State /= Running)
       and then (if Blocking then Reclaimed (P))
       and then (case Finish.State is
                   when Running | Lost => Finish.Code = 0,
                   when Exited         => Finish.Code <= 255,
                   when Signalled      => Finish.Code > 0);

   --  Requests SIGKILL for the child (or its dedicated group).
   --  The caller must still wait, even if signalling fails.
   procedure Kill (P : Child; Result : out Status)
   with Global => (In_Out => Byte_IO.Streams), Pre => not Reclaimed (P);

private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
   package PIDs is new Host_IO_Owners (Natural, 0);
   type Child is limited record
      PID   : PIDs.Owner;
      Group : Boolean := False;
   end record;
   function Reclaimed (P : Child) return Boolean
   is (PIDs.Released (P.PID));
   type Vector (Capacity : Natural) is record
      Data : String (1 .. Capacity) := [others => ASCII.NUL];
      Last : Natural := 0;
   end record
   with Type_Invariant => Vector.Last <= Vector.Capacity;
   function Used (V : Vector) return Natural
   is (V.Last);
   function Packed (V : Vector) return String
   is (V.Data (1 .. V.Last));
   Inherited : constant Vector (0) := (Capacity => 0, others => <>);
end Host_IO.Processes;
