package body Rings
  with SPARK_Mode
is
   function Sound (Q : Queue) return Boolean
   is (for all I in Slot =>
         (if I < Q.Used
          then Q.Data ((Q.Head + I) mod Capacity) = Q.Expected (I)));
   function Length (Q : Queue) return Count
   is (Q.Used);
   function Empty return Queue
   is ((Data     => (others => 0),
        Head     => 0,
        Used     => 0,
        Expected => (others => 0)));
   procedure Push (Q : in out Queue; V : Item) is
   begin
      Q.Data ((Q.Head + Q.Used) mod Capacity) := V;
      Q.Expected (Q.Used) := V;
      Q.Used := Q.Used + 1;
   end Push;
   procedure Pop (Q : in out Queue) is
   begin
      Q.Head := (Q.Head + 1) mod Capacity;
      Q.Used := Q.Used - 1;
      for I in Slot loop
         if I < Q.Used then
            Q.Expected (I) := Q.Expected (I + 1);
         end if;
      end loop;
   end Pop;
   procedure Clear (Q : in out Queue) is
   begin
      Q.Used := 0;
      Q.Head := 0;
   end Clear;
   function Model_First (Q : Queue) return Item
   is (Q.Expected (0));
   function First (Q : Queue) return Item
   is (Q.Data (Q.Head));
end Rings;
