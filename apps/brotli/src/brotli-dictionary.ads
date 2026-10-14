--  Brotli.Dictionary -- static-dictionary references (RFC 7932, section 8).
--
--  A distance beyond the current maximum backward distance names a word of
--  the static dictionary in one of its 121 transformed forms. This package
--  turns a <length, word id> pair into the bytes it stands for.

with Brotli.RFC_Tables;

package Brotli.Dictionary
  with SPARK_Mode => On
is

   subtype Word_Length is Natural range 4 .. 24;

   --  The longest transformed word: a prefix and a suffix of at most
   --  Max_Affix_Length bytes each around a base word of at most 24.
   Max_Transformed_Length : constant :=
     2 * RFC_Tables.Max_Affix_Length + Word_Length'Last;

   subtype Transformed_Length is Natural range 0 .. Max_Transformed_Length;

   type Word_Buffer is array (1 .. Max_Transformed_Length) of Byte;

   --  Write the transformed word that Word_Id names among the words of
   --  Length into Buffer (1 .. Last). Valid is False when the id selects a
   --  transform beyond the 121 the RFC defines; Buffer and Last are then
   --  meaningless.
   procedure Transform_Word
     (Length  : Word_Length;
      Word_Id : Natural;
      Buffer  : out Word_Buffer;
      Last    : out Transformed_Length;
      Valid   : out Boolean)
   with Global => null;

end Brotli.Dictionary;
