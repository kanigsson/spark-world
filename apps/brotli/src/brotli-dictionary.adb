with Brotli.Dictionary_Data; use Brotli.Dictionary_Data;
with Ore;

package body Brotli.Dictionary
  with SPARK_Mode => On
is

   use Brotli.RFC_Tables;
   use type Ore.Byte;

   --  The dictionary holds every word that its geometry says it does. The
   --  tables are constants, so this is a fact about 21 numbers rather than
   --  a property to establish; stating it once here is what lets the
   --  indexing below be proved without unfolding them at every use.
   pragma
     Assert
       (for all L in Word_Length =>
          NWORDS (L) >= 1
          and then DOFFSET (L) + L * NWORDS (L) <= Dictionary_Size);

   --  The RFC's Ferment: change the case of the UTF-8 sequence starting at
   --  Pos, without touching a byte outside the word, and say how many bytes
   --  the sequence took.
   procedure Ferment
     (Buffer : in out Word_Buffer;
      Pos    : Positive;
      Last   : Natural;
      Step   : out Positive)
   with
     Global => null,
     Pre    => Pos <= Last and then Last <= Max_Transformed_Length,
     Post   => Step <= 3;

   procedure Ferment
     (Buffer : in out Word_Buffer;
      Pos    : Positive;
      Last   : Natural;
      Step   : out Positive) is
   begin
      if Buffer (Pos) < 192 then
         if Buffer (Pos) in 97 .. 122 then
            Buffer (Pos) := Buffer (Pos) xor 32;
         end if;
         Step := 1;
      elsif Buffer (Pos) < 224 then
         if Pos + 1 <= Last then
            Buffer (Pos + 1) := Buffer (Pos + 1) xor 32;
         end if;
         Step := 2;
      else
         if Pos + 2 <= Last then
            Buffer (Pos + 2) := Buffer (Pos + 2) xor 5;
         end if;
         Step := 3;
      end if;
   end Ferment;

   procedure Transform_Word
     (Length  : Word_Length;
      Word_Id : Natural;
      Buffer  : out Word_Buffer;
      Last    : out Transformed_Length;
      Valid   : out Boolean)
   is
      Count     : constant Positive := NWORDS (Length);
      Index     : constant Natural := Word_Id mod Count;
      Selector  : constant Natural := Word_Id / Count;
      Prefix    : Affix;
      Suffix    : Affix;
      Operation : Elementary_Transform;
      First     : Natural;   --  the base word's first dictionary index
      Size      : Natural;   --  how many of its bytes survive the omit
      Word_Last : Natural;   --  where the base word ends in Buffer
   begin
      Buffer := [others => 0];
      Last := 0;
      if Selector >= Num_Transforms then
         Valid := False;
         return;
      end if;
      Valid := True;

      Prefix := Affixes (Transforms (Selector).Prefix);
      Suffix := Affixes (Transforms (Selector).Suffix);
      Operation := Transforms (Selector).Operation;

      First := DOFFSET (Length) + Index * Length;
      Size := Length;
      case Operation is
         when 3 .. 11  =>
            --  OmitFirstk of a word no longer than k is empty: OmitFirst9 of
            --  a four-byte word, for one.
            if Operation - 2 >= Length then
               Size := 0;
            else
               First := First + (Operation - 2);
               Size := Length - (Operation - 2);
            end if;

         when 12 .. 20 =>
            if Operation - 11 >= Length then
               Size := 0;
            else
               Size := Length - (Operation - 11);
            end if;

         when others   =>
            null;
      end case;

      for K in 1 .. Prefix.Length loop
         Buffer (Last + 1) := Prefix.Bytes (K);
         Last := Last + 1;
         pragma Loop_Invariant (Last = K);
      end loop;

      for K in 0 .. Size - 1 loop
         Buffer (Last + 1) := Byte_At (First + K);
         Last := Last + 1;
         pragma Loop_Invariant (Last = Prefix.Length + K + 1);
      end loop;
      Word_Last := Last;

      if Operation in 1 .. 2 and then Size > 0 then
         declare
            Pos  : Positive := Prefix.Length + 1;
            Step : Positive;
         begin
            loop
               pragma Loop_Invariant (Pos <= Word_Last);
               pragma Loop_Variant (Increases => Pos);
               Ferment (Buffer, Pos, Word_Last, Step);
               exit when Operation = 1 or else Pos + Step > Word_Last;
               Pos := Pos + Step;
            end loop;
         end;
      end if;

      for K in 1 .. Suffix.Length loop
         Buffer (Last + 1) := Suffix.Bytes (K);
         Last := Last + 1;
         pragma Loop_Invariant (Last = Word_Last + K);
      end loop;
   end Transform_Word;

end Brotli.Dictionary;
