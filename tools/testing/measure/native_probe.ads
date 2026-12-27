--  x86-64 Linux only. Run must return normally and must not re-enter
--  the probe. Query the size and checksum outside the measured region.

generic
   with function Object_Bytes return Natural;
   with function Hits return Natural;
package Native_Probe is
   type Callback is access procedure with Convention => C;
   procedure Measure (Operation : String; Run : Callback);
end Native_Probe;
