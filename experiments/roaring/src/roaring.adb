with Ada.Containers; use Ada.Containers;
package body Roaring with SPARK_Mode is
   -- Distinct sorted 24-bit keys fit comfortably in the map index type.
   procedure Capacity (B : Bitmap) with Ghost,
     Post => Directory.Length (B.Data) < Count_Type'Last
   is
      use Directory.Formal_Model;
      S : constant K.Sequence := Keys (B.Data);
   begin
      if Directory.Length (B.Data) = Count_Type'Last then
         for I in Count_Type range 1 .. Count_Type (Block_Key'Last) + 2 loop
            if I > 1 then
               pragma Assert (K.Get (S, I - 1) < K.Get (S, I));
            end if;
            pragma Loop_Invariant (Count_Type (K.Get (S, I)) >= I - 1);
         end loop;
      end if;
   end Capacity;

   procedure Put (B : in out Bitmap; K : Block_Key; Bits : Block)
     with Post => Get (B, K) = Bits and then
       (for all J in Block_Key => (if J /= K then Get (B, J) = Get (B'Old, J)))
   is
   begin
      if Bits = Empty_Block then
         Directory.Exclude (B.Data, K);
      else
         Capacity (B);
         Directory.Include (B.Data, K, Bits);
      end if;
   end Put;

   procedure Set (B : in out Bitmap; V : Value; Present : Boolean := True) is
      K : constant Block_Key := Block_Key (V / 256);
      Bits : Block := Get (B, K);
   begin
      Bits (Slot (V mod 256)) := Present;
      Put (B, K, Bits);
   end Set;
end Roaring;
