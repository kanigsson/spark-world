--  Brotli -- shared types for the Brotli decoder (RFC 7932).
--
--  The root of the crate: the byte types every child shares and the single
--  status enumeration every layer reports through. The children:
--
--    Brotli.Bit_Readers     -- the bit cursor over the compressed input
--    Brotli.Prefix_Codes    -- reading and decoding the prefix codes
--    Brotli.Dictionary      -- static-dictionary words and their transforms
--    Brotli.Decoding        -- the stream, meta-block and command decoder
--    Brotli.RFC_Tables      -- the small constant tables (generated)
--    Brotli.Dictionary_Data -- the static dictionary (generated)
--
--  DESIGN: resumable and one-shot APIs over caller-provided buffers. No heap,
--  no access types,
--  no recursion, no OS. Malformed input is reported through Status_Type,
--  never by an exception. What is proved is the absence of run-time errors
--  and termination; agreement with the reference decoder is tested.
--
--  The physical types are Ore's, renamed rather than redeclared, so that a
--  caller's array goes straight to Ore.Bit_Cursors without a conversion.

with Ore;

package Brotli
  with Pure, SPARK_Mode => On
is

   subtype Byte is Ore.Byte;
   subtype Byte_Array is Ore.Byte_Array;
   subtype Buffer_Index is Ore.Index;

   --  Every way a decode can end. OK means the stream was well-formed and
   --  complete; Need_Input/Need_Output request streaming buffers; other
   --  values name the first violation encountered.
   type Status_Type is
     (OK,
      Need_Input,               --  streaming: retain suffix and append input
      Need_Output,              --  streaming: provide another output buffer
      Truncated_Input,          --  input ended in the middle of the stream
      Input_Too_Large,          --  more bit positions than a Natural counts
      Output_Too_Small,         --  a meta-block does not fit in Output
      Invalid_Window_Bits,      --  reserved WBITS pattern (large window)
      Invalid_Reserved_Bit,     --  a reserved bit is set
      Invalid_Meta_Block_Length, --  MLEN or MSKIPLEN has a leading zero
      Invalid_Padding,          --  nonzero bits before a byte boundary
      Invalid_Prefix_Code,      --  code lengths over- or under-subscribed
      Invalid_Simple_Code,      --  simple code repeats or exceeds a symbol
      Invalid_Code_Lengths,     --  a repeat code runs past the alphabet
      Invalid_Context_Map,      --  a zero run runs past the context map
      Invalid_Symbol,           --  bits that match no code
      Invalid_Distance,         --  a distance of zero or less
      Invalid_Dictionary_Reference, --  bad word length or transform
      Invalid_Command_Length,   --  a command runs past the meta-block
      No_Progress);             --  commands neither read input nor write

end Brotli;
