--  Brotli.Prefix_Codes -- reading and decoding prefix codes (RFC 7932,
--  section 3).
--
--  A code is kept canonically, as zlib's puff keeps it: the number of codes
--  of each length and the symbols in code order. Beside it is a two-level
--  lookup table in the manner of zlib's inflate: a root table indexed by the
--  next Root_Bits bits of input, whose entry is either the code those bits
--  begin or a link to a second-level table indexed by the bits after them.
--
--  The table is derived from the canonical form and proved only to name
--  symbols of the alphabet and to link within itself; that it agrees with the
--  canonical form is tested. An entry left at zero sends the decoder to a
--  walk of the canonical form, a length at a time, so an entry the builder
--  cannot place costs speed and never changes a result. For a complete code,
--  which is all the readers accept, no entry is left at zero.

with Brotli.Bit_Readers;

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

   --  The width of the root table. Eight bits decode most literals in one
   --  lookup and most other symbols in two.
   Root_Bits : constant := 8;

   subtype Root_Index is Natural range 0 .. 2**Root_Bits - 1;

   --  The room for second-level tables. 824 is what the largest alphabet
   --  needs, by the bound the reference decoder states for a root of eight
   --  bits (1,080 entries in all for 704 symbols); every complete code fits.
   Sub_Size : constant := 824;

   subtype Sub_Index is Natural range 0 .. Sub_Size - 1;

   --  A table entry, one of three kinds:
   --
   --  * zero: decode by walking the canonical form;
   --  * Length * Entry_Scale + Symbol, Length in 1 .. 15: the code of that
   --    length, whose remaining bits are the low bits of the index;
   --  * Link_Base + Bits * Entry_Scale + Offset, Bits in 1 .. 7, in the root
   --    only: the bits after the root's index the second-level table at
   --    Offset in Sub is indexed by.
   Entry_Scale  : constant := 1_024;
   Link_Base    : constant := 16 * Entry_Scale;
   Max_Sub_Bits : constant := Max_Code_Length - Root_Bits;

   subtype Table_Entry is
     Natural range 0 .. Link_Base + Max_Sub_Bits * Entry_Scale + 1_023;

   type Root_Table is array (Root_Index) of Table_Entry
   with Component_Size => 16;

   type Sub_Table is array (Sub_Index) of Table_Entry
   with Component_Size => 16;

   function Link_Bits (E : Table_Entry) return Natural
   is ((E - Link_Base) / Entry_Scale)
   with Pre => E >= Link_Base;

   function Link_Offset (E : Table_Entry) return Natural
   is (E mod Entry_Scale)
   with Pre => E >= Link_Base;

   --  A canonical code. Symbols (Offsets (L) .. Offsets (L) + Counts (L) - 1)
   --  are the symbols of length L in code order. Single marks the one-symbol
   --  code, whose only symbol is read in zero bits. Root and Sub are the
   --  lookup table; they are read only when Num is not zero.
   type Tree is record
      Single  : Boolean := False;
      Num     : Symbol_Count := 0;
      Counts  : Length_Counts := [others => 0];
      Offsets : Length_Counts := [others => 0];
      Symbols : Symbol_Table := [others => 0];
      Root    : Root_Table := [others => 0];
      Sub     : Sub_Table := [others => 0];
   end record;

   --  What decoding needs of a tree over an alphabet of Limit symbols: the
   --  canonical form and the table name only symbols of the alphabet, and the
   --  table links only within itself. Defined in the private part, so that a
   --  client's proof reasons with the contracts below and is not handed the
   --  quantifiers over every table entry.
   function Valid (T : Tree; Limit : Alphabet_Size) return Boolean
   with Ghost;

   --  The code with no symbols, as a default or cleared tree is.
   function Is_Empty (T : Tree) return Boolean
   is (T.Num = 0
       and then not T.Single
       and then (for all L in Nonzero_Length =>
                   T.Counts (L) = 0 and then T.Offsets (L) = 0))
   with Ghost;

   --  A tree with no symbols is Valid over any alphabet, its table unread.
   procedure Lemma_Empty_Valid (T : Tree; Limit : Alphabet_Size)
   with Ghost, Global => null, Pre => Is_Empty (T), Post => Valid (T, Limit);

   --  Empty T in place: the code with no symbols, Valid over any alphabet.
   --  Only the fields Valid reads are written, which is what makes clearing
   --  a whole group of trees cheap: the table is not among them, since with
   --  no symbols it is not read.
   procedure Clear (T : in out Tree)
   with
     Global => null,
     Post   =>
       Is_Empty (T) and then (for all L in Alphabet_Size => Valid (T, L));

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
     Inline,
     Pre    => Valid (T, Limit),
     Post   =>
       Status in OK | Truncated_Input | Invalid_Symbol
       and then Value < Limit
       and then Position >= Position'Old;

private

   --  What the canonical walk needs of a tree over an alphabet of Limit
   --  symbols: every length's run of symbols lies within the Num filled in,
   --  and each of those is a symbol of the alphabet.
   function Canonical_OK (T : Tree; Limit : Alphabet_Size) return Boolean
   is (T.Num <= Limit
       and then (if T.Single then T.Num = 1)
       and then (for all L in Nonzero_Length =>
                   T.Offsets (L) <= T.Num
                   and then T.Counts (L) <= T.Num - T.Offsets (L))
       and then (for all I in 0 .. T.Num - 1 => T.Symbols (I) < Limit))
   with Ghost;

   --  What the lookup needs: a root entry either names a symbol of the
   --  alphabet or links to a table that lies within Sub, and a second-level
   --  entry names a symbol of the alphabet.
   function Root_OK (T : Tree; Limit : Alphabet_Size) return Boolean
   is (for all I in Root_Index =>
         (if T.Root (I) >= Link_Base
          then
            Link_Bits (T.Root (I)) in 1 .. Max_Sub_Bits
            and then Link_Offset (T.Root (I))
                     + Bit_Readers.Pow2 (Link_Bits (T.Root (I)))
                     <= Sub_Size
          else T.Root (I) mod Entry_Scale < Limit))
   with Ghost;

   function Sub_OK (T : Tree; Limit : Alphabet_Size) return Boolean
   is (for all I in Sub_Index =>
         T.Sub (I) < Link_Base and then T.Sub (I) mod Entry_Scale < Limit)
   with Ghost;

   function Valid (T : Tree; Limit : Alphabet_Size) return Boolean
   is (Canonical_OK (T, Limit)
       and then (if T.Num > 0
                 then Root_OK (T, Limit) and then Sub_OK (T, Limit)));

end Brotli.Prefix_Codes;
