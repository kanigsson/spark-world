--  Brotli.Bit_Readers -- the cursor over the compressed input.
--
--  A Brotli stream is numbered from the least significant bit of each byte,
--  and every field, prefix codes included, is read one bit at a time with the
--  first bit taken landing lowest in the value; Ore.Bit_Cursors does the
--  reading. The cursor is a Natural bit position from the start of Input,
--  advanced only by a successful read, so that a loop that reads can use it
--  as its variant.

package Brotli.Bit_Readers
  with Pure, SPARK_Mode => On
is

   --  The widest field the format has: the extra bits of the longest block,
   --  insert and copy lengths and of a distance.
   subtype Field_Width is Natural range 0 .. 24;

   --  2 ** Width, tabulated so that bounds on a field are facts about an
   --  array element rather than about an exponent.
   Pow2 : constant array (Field_Width) of Positive :=
     [1,
      2,
      4,
      8,
      16,
      32,
      64,
      128,
      256,
      512,
      1_024,
      2_048,
      4_096,
      8_192,
      16_384,
      32_768,
      65_536,
      131_072,
      262_144,
      524_288,
      1_048_576,
      2_097_152,
      4_194_304,
      8_388_608,
      16_777_216];

   --  Read Width bits at Position as an unsigned number and advance past
   --  them, or report Truncated_Input and leave Position where it was.
   procedure Read
     (Input    : Byte_Array;
      Position : in out Natural;
      Width    : Field_Width;
      Value    : out Natural;
      Status   : out Status_Type)
   with
     Global => null,
     Post   =>
       Status in OK | Truncated_Input
       and then Value < Pow2 (Width)
       and then (if Status = OK
                 then Position = Position'Old + Width
                 else Position = Position'Old and then Value = 0);

   --  Advance to the next byte boundary, checking that the bits skipped are
   --  zero as the RFC requires of every such padding.
   procedure Skip_Padding
     (Input : Byte_Array; Position : in out Natural; Status : out Status_Type)
   with
     Global => null,
     Post   =>
       Status in OK | Truncated_Input | Invalid_Padding
       and then Position >= Position'Old
       and then (if Status = OK then Position mod 8 = 0);

   --  The number of whole bytes of Input not yet consumed from a
   --  byte-aligned Position.
   function Bytes_Left (Input : Byte_Array; Position : Natural) return Natural
   is (if Position / 8 >= Input'Length then 0 else Input'Length - Position / 8)
   with Global => null, Pre => Position mod 8 = 0;

end Brotli.Bit_Readers;
