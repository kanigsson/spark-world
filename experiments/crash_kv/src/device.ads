with KV_Model;

package Device
  with SPARK_Mode
is
   subtype Address is Positive range 1 .. 10;
   subtype Word is KV_Model.Value;
   type Image is array (Address) of Word;
   D : Image := (others => 0);
   --  TRUSTED synchronous, durable, atomic word write. No pending writes.
   procedure Write (A : Address; V : Word)
   with
     Global       => (In_Out => D),
     Always_Terminates,
     Post         => D = D'Old'Update (A => V),
     Program_Exit => D = D'Old or D = D'Old'Update (A => V);

   --  A barrier is redundant for the synchronous device. The symbolic
   --  buffered device makes all pending writes durable here.
   procedure Flush
   with Global => null, Always_Terminates;
end Device;
