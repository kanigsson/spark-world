--  Blocking descriptor I/O. The caller owns the descriptor and framing.

package Byte_IO
  with
    SPARK_Mode,
    Initializes    => null,
    Abstract_State => (Streams with External)
is
   type Read_Status is (Progress, End_Of_Input, Read_Error);
   type Write_Status is (Complete, Broken_Pipe, Write_Error);

   --  Append up to Target - Used bytes. A short read is progress.
   procedure Read_Some
     (FD     : Integer;
      Buffer : in out String;
      Used   : in out Natural;
      Target : Positive;
      Status : out Read_Status)
   with
     Global => (In_Out => Streams),
     Pre    => Used < Target and then Target <= Buffer'Length,
     Post   =>
       (if Status = Progress
        then Used in Used'Old + 1 .. Target
        else Used = Used'Old);

   --  A failed write may already have transferred a prefix.
   procedure Write_All (FD : Integer; Data : String; Status : out Write_Status)
   with Global => (In_Out => Streams);
end Byte_IO;
