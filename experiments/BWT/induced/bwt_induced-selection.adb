with BWT_Induced.Positions;

package body BWT_Induced.Selection
  with SPARK_Mode
is
   procedure Monotone (Marks : Numbers; Low, High : Natural) is
   begin
      if Low < High then
         Monotone (Marks, Low, High - 1);
      end if;
   end Monotone;

   procedure Unmarked_Interval (Marks : Numbers; Low, High : Natural) is
   begin
      if Low < High then
         Unmarked_Interval (Marks, Low, High - 1);
      end if;
   end Unmarked_Interval;

   procedure Selected_Order (Marks : Numbers; P : Natural; Q : Positive) is
   begin
      Monotone (Marks, P, Q - 1);
   end Selected_Order;

   procedure Same_Count (Left, Right : Numbers; Through : Natural) is
   begin
      if Through > 0 then
         Same_Count (Left, Right, Through - 1);
      end if;
   end Same_Count;

   procedure Marked (Before, After : Numbers; P : Positive; Through : Natural)
   is
   begin
      if Through > 0 then
         Marked (Before, After, P, Through - 1);
      end if;
   end Marked;

   procedure Prefix_Count (SA, Marks : Numbers; M : Natural) is
      Seen : Numbers (1 .. Marks'Length) := (others => 0);
   begin
      Unmarked_Interval (Seen, 0, Seen'Length);
      for I in 1 .. M loop
         pragma Loop_Invariant (Count (Seen, Seen'Length) = I - 1);
         pragma
           Loop_Invariant
             (for all P in Seen'Range =>
                (Seen (P) > 0) = (for some J in 1 .. I - 1 => SA (J) = P));
         declare
            P      : constant Positive := SA (I);
            Before : constant Numbers := Seen;
         begin
            pragma Assert (Seen (P) = 0);
            Seen (P) := 1;
            Marked (Before, Seen, P, Seen'Length);
         end;
      end loop;
      Same_Count (Seen, Marks, Marks'Length);
   end Prefix_Count;
   procedure Ordered_Ordinals (Map, Marks : Numbers) is
   begin
      for I in Map'Range loop
         for J in I + 1 .. Map'Last loop
            if Map (J) <= Map (I) then
               Monotone (Marks, Map (J), Map (I));
               pragma Assert (False);
            end if;
            pragma
              Loop_Invariant (for all K in I + 1 .. J => Map (I) < Map (K));
         end loop;
         pragma
           Loop_Invariant
             (for all H in Map'First .. I =>
                (for all J in H + 1 .. Map'Last => Map (H) < Map (J)));
      end loop;
   end Ordered_Ordinals;

   procedure Reordered (SA, Marks, Order, Map : Numbers) is
      Inv : constant Numbers := Positions.Inverse (Order);
   begin
      for P in Marks'Range loop
         if Marks (P) > 0 then
            pragma Assert (Order (Inv (Count (Marks, P))) = Count (Marks, P));
            pragma Assert (SA (Inv (Count (Marks, P))) = P);
         end if;
         pragma
           Loop_Invariant
             (for all Q in Marks'First .. P =>
                (if Marks (Q) > 0
                 then (for some I in Order'Range => SA (I) = Q)));
      end loop;
   end Reordered;
end BWT_Induced.Selection;
