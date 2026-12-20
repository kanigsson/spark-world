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
     Always_Terminates => False,
     Global            => (In_Out => Streams),
     Pre               => Used < Target and then Target <= Buffer'Length,
     Post              =>
       (Static =>
          (if Status = Progress
           then Used in Used'Old + 1 .. Target
           else Used = Used'Old)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First < Used'Old
                         or else K - Buffer'First >= Used
                       then Buffer (K) = Buffer'Old (K))));

   --  Progress means the exact target has been reached (possibly zero).
   procedure Read_Exact
     (FD     : Integer;
      Buffer : in out String;
      Used   : in out Natural;
      Target : Natural;
      Status : out Read_Status)
   with
     Always_Terminates => False,
     Global            => (In_Out => Streams),
     Pre               => Used <= Target and then Target <= Buffer'Length,
     Post              =>
       (Static =>
          Used in Used'Old .. Target
          and then (Status = Progress) = (Used = Target)
          and then (for all K in Buffer'Range =>
                      (if K - Buffer'First < Used'Old
                         or else K - Buffer'First >= Used
                       then Buffer (K) = Buffer'Old (K))));

   --  Complete means one positive write. Sent may be shorter than Data.
   procedure Write_Some
     (FD     : Integer;
      Data   : String;
      Sent   : out Natural;
      Status : out Write_Status)
   with
     Always_Terminates => False,
     Global            => (In_Out => Streams),
     Pre               => Data'Length > 0,
     Post              =>
       Sent <= Data'Length and then (Status = Complete) = (Sent > 0);

   procedure Write_All
     (FD     : Integer;
      Data   : String;
      Sent   : out Natural;
      Status : out Write_Status)
   with
     Always_Terminates => False,
     Global            => (In_Out => Streams),
     Post              =>
       Sent <= Data'Length and then (Status = Complete) = (Sent = Data'Length);

   --  A failed write may already have transferred a prefix.
   procedure Write_All (FD : Integer; Data : String; Status : out Write_Status)
   with Always_Terminates => False, Global => (In_Out => Streams);
end Byte_IO;
