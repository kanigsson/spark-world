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
      IO_Error);

   function Valid_Name (Name : String) return Boolean
   is (Name'Length > 0 and then (for all C of Name => C /= ASCII.NUL));

private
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
