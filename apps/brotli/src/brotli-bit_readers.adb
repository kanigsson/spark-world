package body Brotli.Bit_Readers
  with SPARK_Mode => On
is

   use Interfaces;

   function Window (Input : Byte_Array; Position : Natural) return Unsigned_64
   is
      B : constant Natural := Position / 8;
      W : Unsigned_64 := 0;
   begin
      if B < Input'Length and then Input'Length - B >= 8 then
         declare
            F : constant Buffer_Index := Input'First + B;
            --  A copy with constant bounds, so that the compiler sees eight
            --  consecutive bytes and turns the assembly below into one load.
            C : constant Byte_Array (1 .. 8) := Input (F .. F + 7);
         begin
            W :=
              Unsigned_64 (C (1))
              or Shift_Left (Unsigned_64 (C (2)), 8)
              or Shift_Left (Unsigned_64 (C (3)), 16)
              or Shift_Left (Unsigned_64 (C (4)), 24)
              or Shift_Left (Unsigned_64 (C (5)), 32)
              or Shift_Left (Unsigned_64 (C (6)), 40)
              or Shift_Left (Unsigned_64 (C (7)), 48)
              or Shift_Left (Unsigned_64 (C (8)), 56);
         end;
      elsif B < Input'Length then
         --  Near the end: the bytes that remain, zeros above them.
         for K in reverse 0 .. Input'Length - B - 1 loop
            W :=
              Shift_Left (W, 8) or Unsigned_64 (Input (Input'First + B + K));
         end loop;
      end if;
      return Shift_Right (W, Position mod 8);
   end Window;

   procedure Read
     (Input    : Byte_Array;
      Position : in out Natural;
      Width    : Field_Width;
      Value    : out Natural;
      Status   : out Status_Type)
   is
      Mask  : constant Unsigned_64 := Unsigned_64 (Pow2 (Width)) - 1;
      Field : Unsigned_64;
   begin
      if Width = 0 then
         --  The commonest width of an extra-bits field.
         Value := 0;
         Status := OK;
      elsif Fits (Input, Position, Width) then
         Field := Window (Input, Position) and Mask;
         pragma Assert (Field <= Mask);
         Value := Natural (Field);
         Position := Position + Width;
         Status := OK;
      else
         Value := 0;
         Status := Truncated_Input;
      end if;
   end Read;

   procedure Skip_Padding
     (Input : Byte_Array; Position : in out Natural; Status : out Status_Type)
   is
      Width : constant Field_Width := (8 - Position mod 8) mod 8;
      Bits  : Natural;
   begin
      Read (Input, Position, Width, Bits, Status);
      if Status = OK and then Bits /= 0 then
         Status := Invalid_Padding;
      end if;
   end Skip_Padding;

end Brotli.Bit_Readers;
