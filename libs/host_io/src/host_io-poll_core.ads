with Byte_IO;

private package Host_IO.Poll_Core
  with SPARK_Mode
is
   type Numbers is array (Positive range <>) of Integer with Convention => C;
   procedure Poll
     (FDs, Writes : Numbers;
      Timeout     : Natural;
      Triggered   : out Numbers;
      Result      : out Status)
   with
     Global => (In_Out => Byte_IO.Streams),
     Pre    =>
       FDs'Length in 1 .. 64
       and then FDs'Length = Writes'Length
       and then FDs'Length = Triggered'Length,
     Post   =>
       Result in Ok | Timed_Out | Interrupted | IO_Error
       and then (Result = Ok) = (for some X of Triggered => X /= 0);
end Host_IO.Poll_Core;
