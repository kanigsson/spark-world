with Native; use Native;

--  Stop the command, collect its status and release its resources. Idle
--  means we no longer own the child, including after a failed operation.

procedure Collect (Host : Platform; Final : out Cleanup)
with
  SPARK_Mode,
  Always_Terminates => False,
  Global            => (In_Out => Child),
  Pre               => Life = Active,
  Post              => Life = Idle;
