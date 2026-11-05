package body Store
  with SPARK_Mode
is
   procedure Recover is
   begin
      null;
   end Recover;
   procedure Put (K : Key; V : Value) is
      Target : constant Map := Updated (View, K, V);
   begin
      if Device.D (1) = 0 then
         Device.Write (5, Target (1));
         Device.Write (6, Target (2));
         Device.Write (7, Target (3));
         Device.Write (1, 1);
      else
         Device.Write (2, Target (1));
         Device.Write (3, Target (2));
         Device.Write (4, Target (3));
         Device.Write (1, 0);
      end if;
   end Put;
end Store;
