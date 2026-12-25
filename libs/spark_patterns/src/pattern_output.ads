--  The only external effect of Dump is writing bytes to standard
--  output. The C library owns the stream and returns a negative value
--  if it cannot write the byte.
with Interfaces.C;

package Pattern_Output
  with
    SPARK_Mode,
    Preelaborate,
    Initializes    => null,
    Abstract_State =>
      (Stream with External => (Async_Readers, Effective_Writes))
is
   function Putchar (Byte : Interfaces.C.int) return Interfaces.C.int
   with
     Import,
     Convention    => C,
     External_Name => "putchar",
     Side_Effects,
     Global        => (Output => Stream),
     Always_Terminates,
     Pre           => Byte in 0 .. 255;
end Pattern_Output;
