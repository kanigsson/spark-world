private with Host_IO_Owners;
with Fast_Strings.Buffers;

package Host_IO
  with SPARK_Mode
is
   type Status is
     (Ok,
      Missing,
      Already_Exists,
      Denied,
      Invalid_Name,
      Wrong_Kind,
      No_Space,
      Limit_Exceeded,
      End_Of_Input,
      Broken_Pipe,
      Stopped,
      Would_Block,
      Timed_Out,
      Interrupted,
      Address_In_Use,
      Connection_Refused,
      Connection_Reset,
      Unreachable,
      Truncated,
      IO_Error);

   function Valid_Name (Name : String) return Boolean
   is (Name'Length > 0 and then (for all C of Name => C /= ASCII.NUL));

   --  A pipe end can be borrowed for transfer, polling or redirection.
   type Direction is (Reading, Writing);
   --  One borrowed selection, consumed by Polling.Wait.
   type Poll_Request is limited private
   with Default_Initial_Condition => not Selected (Poll_Request);
   function Selected (Item : Poll_Request) return Boolean
   with Global => null;
   type Pipe_End is limited private
   with
     Default_Initial_Condition => Reclaimed (Pipe_End),
     Annotate                  => (GNATprove, Ownership, "Needs_Reclamation");
   function Reclaimed (Pipe : Pipe_End) return Boolean
   with Global => null, Annotate => (GNATprove, Ownership, "Is_Reclaimed");
   function Side (Pipe : Pipe_End) return Direction
   with Global => null, Pre => not Reclaimed (Pipe);
private
   pragma Annotate (GNATprove, Hide_Info, "Private_Part");

   type Poll_Request is limited record
      FD  : Integer := -1;
      Way : Direction := Reading;
   end record;
   function Selected (Item : Poll_Request) return Boolean
   is (Item.FD >= 0);
   subtype Pipe_FD is Integer range -1 .. Integer'Last;
   package Pipe_Handles is new Host_IO_Owners (Pipe_FD, -1);
   type Pipe_End is limited record
      Handle : Pipe_Handles.Owner;
      Way    : Direction := Reading;
   end record;
   function Reclaimed (Pipe : Pipe_End) return Boolean
   is (Pipe_Handles.Released (Pipe.Handle));
   function Side (Pipe : Pipe_End) return Direction
   is (Pipe.Way);
   function Number (Pipe : Pipe_End) return Pipe_FD
   is (Pipe_Handles.Value (Pipe.Handle))
   with Post => (Number'Result = -1) = Reclaimed (Pipe);
   --  Variable length observations never return a truncated value.
   procedure Deliver
     (Value  : String;
      Buffer : in out String;
      Length : out Natural;
      Result : out Status)
   with
     Global => null,
     Always_Terminates,
     Post   =>
       Length = Value'Length
       and then (if Length <= Buffer'Length
                 then
                   Result = Ok
                   and then Fast_Strings.Buffers.Slice (Buffer, 0, Length)
                            = Value
                 else Result = No_Space and then Buffer = Buffer'Old);
end Host_IO;
