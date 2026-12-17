package body Accounting
  with SPARK_Mode
is
   -- The count changes exactly when the prefix reaches the new bit.
   procedure Marked (Before, After : Bitmap; K : Slot)
   with
     Ghost,
     Pre  => not Before (K) and After = (Before with delta K => True),
     Post => Used (After, Slot'Last) = Used (Before, Slot'Last) + 1;

   procedure Marked (Before, After : Bitmap; K : Slot) is
   begin
      for I in 0 .. Slot'Last loop
         pragma
           Loop_Invariant
             (Used (After, I) = Used (Before, I) + Boolean'Pos (I >= K));
      end loop;
   end Marked;

   procedure Reserve (B : in out Bitmap; At_Slot : Slot) is
      Before : constant Bitmap := B
      with Ghost;
   begin
      B (At_Slot) := True;
      Marked (Before, B, At_Slot);
   end Reserve;

   procedure Move (B : in out Bitmap; Source, Target : Slot) is
      Before : constant Bitmap := B
      with Ghost;
   begin
      B (Source) := False;
      -- Putting Source back would reconstruct Before.
      Marked (B, Before, Source);
      Reserve (B, Target);
   end Move;
end Accounting;
