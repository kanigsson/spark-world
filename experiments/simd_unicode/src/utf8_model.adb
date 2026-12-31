package body UTF8_Model
  with SPARK_Mode
is
   procedure Consume (S : String; I : Offset; W : Natural) is
   begin
      null;
   end Consume;

   --  Conversely, a failure at a boundary forces a local error at or
   --  before the sentinel. At most three following bytes are relevant.
   procedure Reject (S : String; I : Offset)
   with
     Pre  =>
       I < Position (S'Length)
       and then Boundary (S, I)
       and then Next (S, I) = 0,
     Post => not Checked (S, Position (S'Length) + 1)
   is
      N : constant Offset := Position (S'Length);
   begin
      if Checked (S, N + 1) then
         pragma Assert (Valid_At (S, I) and Valid_At (S, I + 1));
         pragma Assert (if I + 2 <= N then Valid_At (S, I + 2));
         pragma Assert (if I + 3 <= N then Valid_At (S, I + 3));
         pragma Assert (Next (S, I) > 0);
      end if;
   end Reject;

   function Valid (S : String) return Boolean is
      I : Offset := 0;
      W : Natural;
   begin
      while I < Position (S'Length) loop
         pragma
           Loop_Invariant
             (I <= Position (S'Length) and Checked (S, I) and Boundary (S, I));
         pragma Loop_Variant (Increases => I);
         W := Next (S, I);
         if W = 0 then
            Reject (S, I);
            return False;
         end if;
         Consume (S, I, W);
         I := I + Position (W);
      end loop;
      pragma Assert (Valid_At (S, I));
      return True;
   end Valid;
end UTF8_Model;
