--  Brotli.Prefix_Codes -- reading and decoding prefix codes (RFC 7932,
--  section 3).
--
--  A code is kept canonically, as zlib's puff keeps it: the number of codes
--  of each length and the symbols in code order. Decoding walks the lengths
--  one bit at a time. There is no lookup table to build, and so no table
--  invariant to prove; the price is speed, which is not what this decoder is
--  for.

package Brotli.Prefix_Codes
  with Pure, SPARK_Mode => On
is

   --  The largest alphabet: insert-and-copy lengths. Every other alphabet
   --  (literals 256, distances at most 520, block types at most 258, block
   --  counts 26, context maps at most 272) fits under it.
   Max_Alphabet : constant := 704;

   subtype Symbol is Natural range 0 .. Max_Alphabet - 1;
   subtype Symbol_Count is Natural range 0 .. Max_Alphabet;

   --  Every alphabet the format reads a code over has at least two symbols,
   --  which is what makes the width of a simple code's symbols well defined.
   subtype Alphabet_Size is Positive range 2 .. Max_Alphabet;

   Max_Code_Length : constant := 15;

   subtype Code_Length is Natural range 0 .. Max_Code_Length;
   subtype Nonzero_Length is Code_Length range 1 .. Max_Code_Length;

   type Length_Counts is array (Nonzero_Length) of Symbol_Count;

   type Symbol_Table is array (Symbol) of Symbol with Component_Size => 16;

   --  A canonical code. Symbols (Offsets (L) .. Offsets (L) + Counts (L) - 1)
   --  are the symbols of length L in code order. Single marks the one-symbol
   --  code, whose only symbol is read in zero bits.
   type Tree is record
      Single  : Boolean := False;
      Num     : Symbol_Count := 0;
      Counts  : Length_Counts := [others => 0];
      Offsets : Length_Counts := [others => 0];
      Symbols : Symbol_Table := [others => 0];
   end record;

   --  What decoding needs of a tree over an alphabet of Limit symbols: every
   --  length's run of symbols lies within the Num filled in, and each of
   --  those is a symbol of the alphabet. The default tree satisfies it for
   --  every Limit, having no symbols at all.
   function Valid (T : Tree; Limit : Alphabet_Size) return Boolean
   is (T.Num <= Limit
       and then (if T.Single then T.Num = 1)
       and then (for all L in Nonzero_Length =>
                   T.Offsets (L) <= T.Num
                   and then T.Counts (L) <= T.Num - T.Offsets (L))
       and then (for all I in 0 .. T.Num - 1 => T.Symbols (I) < Limit))
   with Ghost;

   --  Empty T in place: the code with no symbols, Valid over any alphabet.
   --  Only the fields Valid reads are written, which is what makes clearing
   --  a whole group of trees cheap.
   procedure Clear (T : in out Tree)
   with
     Global => null,
     Post   =>
       T.Num = 0
       and then not T.Single
       and then (for all L in Nonzero_Length =>
                   T.Counts (L) = 0 and then T.Offsets (L) = 0);

   --  Read one prefix code over an alphabet of Limit symbols, simple or
   --  complex, and build it. On failure T is still Valid, so a caller need
   --  not distinguish a tree it failed to read from one it never read.
   procedure Read_Code
     (Input    : Byte_Array;
      Position : in out Natural;
      Limit    : Alphabet_Size;
      T        : out Tree;
      Status   : out Status_Type)
   with
     Global => null,
     Post   => Valid (T, Limit) and then Position >= Position'Old;

   --  Decode one symbol with T.
   procedure Read_Symbol
     (Input    : Byte_Array;
      Position : in out Natural;
      T        : Tree;
      Limit    : Alphabet_Size;
      Value    : out Symbol;
      Status   : out Status_Type)
   with
     Global => null,
     Pre    => Valid (T, Limit),
     Post   =>
       Status in OK | Truncated_Input | Invalid_Symbol
       and then Value < Limit
       and then Position >= Position'Old;

end Brotli.Prefix_Codes;
