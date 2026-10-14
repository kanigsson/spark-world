with Ore;
with Ore.Bit_Cursors;

package body Brotli.Bit_Readers
  with SPARK_Mode => On
is

   use type Ore.Word32;

   procedure Read
     (Input    : Byte_Array;
      Position : in out Natural;
      Width    : Field_Width;
      Value    : out Natural;
      Status   : out Status_Type)
   is
      Field   : Ore.Word32;
      Success : Boolean;
   begin
      Ore.Bit_Cursors.Take_Bits
        (A         => Input,
         Position  => Position,
         Count     => Width,
         Numbering => Ore.Bit_Cursors.Lsb_First,
         Order     => Ore.Bit_Cursors.Low_Bit_First,
         Value     => Field,
         Success   => Success);
      if Success then
         pragma Assert (Field <= Ore.Word32 (Pow2 (Width)) - 1);
         Value := Natural (Field);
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
