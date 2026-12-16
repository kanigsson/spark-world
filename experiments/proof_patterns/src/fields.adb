package body Fields
  with SPARK_Mode
is
   function Extract
     (X : Unsigned_16; Offset, Width : Distance) return Unsigned_16
   is
      Y    : constant Unsigned_16 := Shift_Right (X, Offset);
      Mask : constant Unsigned_16 := Shift_Left (1, Width) - 1;
   begin
      pragma Assert (Y = X / 2**Offset);
      pragma Assert ((Y and Mask) = Y mod 2**Width);
      return Y and Mask;
   end Extract;

   function Round_Down (X : Unsigned_16; Bits : Distance) return Unsigned_16 is
      Y : constant Unsigned_16 := Shift_Right (X, Bits);
   begin
      pragma Assert (Y = X / 2**Bits);
      pragma Assert (Shift_Left (Y, Bits) = Y * 2**Bits);
      return Shift_Left (Y, Bits);
   end Round_Down;
end Fields;
