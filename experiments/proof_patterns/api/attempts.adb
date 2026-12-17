package body Attempts
  with SPARK_Mode
is
   procedure Try_Push
     (V : in out Vector; X : Character; Accepted : out Boolean) is
   begin
      Accepted := Length (V) < Capacity;
      if Accepted then
         Push (V, X);
      end if;
   end Try_Push;
end Attempts;
