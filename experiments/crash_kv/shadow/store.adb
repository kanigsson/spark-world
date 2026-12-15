package body Store
  with SPARK_Mode
is
   procedure Recover is
   begin
      null;
   end Recover;
   procedure Commit (Target : Map) is
   begin
      if Device.D (1) = 0 then
         Device.Write (5, Target (1));
         Device.Write (6, Target (2));
         Device.Write (7, Target (3));
         Device.Flush;
         Device.Write (1, 1);
         Device.Flush;
      else
         Device.Write (2, Target (1));
         Device.Write (3, Target (2));
         Device.Write (4, Target (3));
         Device.Flush;
         Device.Write (1, 0);
         Device.Flush;
      end if;
   end Commit;
   procedure Put (K : Key; V : Value) is
   begin
      Commit (Updated (View, K, V));
   end Put;
end Store;
