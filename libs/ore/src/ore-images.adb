package body Ore.Images
  with SPARK_Mode => On
is

   Lower_Digits : constant String := "0123456789abcdef";
   Upper_Digits : constant String := "0123456789ABCDEF";

   ---------------
   -- Hex_Digit --
   ---------------

   function Hex_Digit
     (Value : Nibble; Casing : Letter_Case := Lower_Case) return Hex_Character
   is (case Casing is
         when Lower_Case => Lower_Digits (Lower_Digits'First + Value),
         when Upper_Case => Upper_Digits (Upper_Digits'First + Value));

   --------------
   -- Hex_Pair --
   --------------

   function Hex_Pair
     (Value : Byte; Casing : Letter_Case := Lower_Case) return String
   is (Hex_Digit (Natural (Value) / 16, Casing)
       & Hex_Digit (Natural (Value) mod 16, Casing));

   -------------
   -- Decimal --
   -------------

   procedure Full_Width (Value : Natural)
   with Ghost => Static, Post => Decimal_Prefix (Value, Max_Decimal_Length) = 0
   is
      Rest : Natural := Value;
   begin
      --  The width of Natural is static. Unrolling the digits avoids a
      --  power of ten that exceeds the result type.
      for Places in 1 .. Max_Decimal_Length loop
         Rest := Rest / 10;
         pragma Assert (Rest = Decimal_Prefix (Value, Places));
      end loop;
      pragma Assert (Rest = 0);
   end Full_Width;

   function Decimal (Value : Natural) return String is
      --  Filled from the right, so the digits land in order and the result is
      --  the tail actually written. Pre-filling with '0' makes "every
      --  character is a digit" hold from the start, so the loop carries it
      --  without a quantifier over the written part alone.
      Text  : String (1 .. Max_Decimal_Length) := (others => '0');
      First : Positive;
      Rest  : Natural := Value;
   begin
      Full_Width (Value);
      for I in reverse 1 .. Max_Decimal_Length loop
         pragma Loop_Invariant (for all C of Text => C in '0' .. '9');
         pragma Loop_Invariant (Rest > 0 or else I = Max_Decimal_Length);
         pragma
           Loop_Invariant
             (Rest = Decimal_Prefix (Value, Max_Decimal_Length - I));
         pragma
           Loop_Invariant
             (for all J in I + 1 .. Max_Decimal_Length =>
                Character'Pos (Text (J)) - Character'Pos ('0')
                = Decimal_Prefix (Value, Max_Decimal_Length - J) mod 10);

         Text (I) := Character'Val (Character'Pos ('0') + Rest mod 10);
         pragma
           Assert
             (for all J in I .. Max_Decimal_Length =>
                Character'Pos (Text (J)) - Character'Pos ('0')
                = Decimal_Prefix (Value, Max_Decimal_Length - J) mod 10);
         First := I;
         Rest := Rest / 10;
         pragma
           Assert (Rest = Decimal_Prefix (Value, Max_Decimal_Length - I + 1));
         exit when Rest = 0;
      end loop;
      return Text (First .. Max_Decimal_Length);
   end Decimal;

   ---------
   -- Hex --
   ---------

   function Hex
     (Value : Natural; Casing : Letter_Case := Lower_Case) return String
   is
      Text  : String (1 .. Max_Hex_Length) := (others => '0');
      First : Positive;
      Rest  : Natural := Value;
   begin
      pragma Assert (Long_Long_Integer (Natural'Last) < 16**Max_Hex_Length);
      for I in reverse 1 .. Max_Hex_Length loop
         pragma Loop_Invariant (Long_Long_Integer (Rest) < 16**I);
         pragma Loop_Invariant (for all C of Text => C in Hex_Character);
         pragma Loop_Invariant (Rest > 0 or else I = Max_Hex_Length);

         Text (I) := Hex_Digit (Rest mod 16, Casing);
         First := I;
         Rest := Rest / 16;
         exit when Rest = 0;
      end loop;
      return Text (First .. Max_Hex_Length);
   end Hex;

end Ore.Images;
