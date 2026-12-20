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
private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");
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
