with Interfaces;
use type Interfaces.Unsigned_16;
with Native; use Native;

--  Encode argv from First onwards using Windows C runtime quoting.
--  Keep one UTF-16 unit for the NUL, including when reporting overflow.

procedure Encode_Windows_Command
  (First : Positive; Command : in out Command_Line; Valid : out Boolean)
with SPARK_Mode, Pre => First <= Arg_Count, Post => Command (Command'Last) = 0;
