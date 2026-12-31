package body FS_Codecs.UTF16_Lanes
  with SPARK_Mode
is
   --  Bias both operands for the signed comparison instruction.
   function Flags (X : Words; Threshold : Unsigned_16) return Words is
      Biased : constant Words := W (B (X) xor B (Words'(others => 16#8000#)));
   begin
      pragma
        Assert (for all I in Words'Range => Biased (I) = (X (I) xor 16#8000#));
      return Above (Biased, (others => Threshold xor 16#8000#));
   end Flags;

   function Empty (X : Words) return Boolean is
      Y : constant Bytes := B (X);
   begin
      pragma
        Assert
          (for all I in Words'Range =>
             (X (I) = 0) = (Y (2 * I) = 0 and Y (2 * I + 1) = 0));
      for J in Lane loop
         pragma Assert (if X (J / 2) = 0 then Y (J) = 0);
      end loop;
      pragma Assert (if (for all I in Words'Range => X (I) = 0) then Y = Zero);
      return All_Zero (Y);
   end Empty;

   --  D800..DFFF share their five most significant bits.
   function Ordinary (X : Words) return Boolean is
      Top : constant Words := W (B (X) and B (Words'(others => 16#F800#)));
      S   : constant Words := In_Register (Equal (Top, (others => 16#D800#)));
   begin
      pragma
        Assert (for all I in Words'Range => Top (I) = (X (I) and 16#F800#));
      pragma
        Assert (for all I in Words'Range => (S (I) = 0) = BMP (Code (X, I)));
      return Empty (S);
   end Ordinary;

   --  The low byte is ASCII or the final continuation. Clear bit 6
   --  only for multibyte lanes. The high byte is either a two-byte
   --  lead (110xxxxx) or the middle continuation of a triple.
   function Tail_Word (V, M, H : Unsigned_16) return Unsigned_16
   is ((((V and 127) or (M and 128)) and (65535 xor (M and 64)))
       or Shift_Left ((Shift_Right (V, 6) and 63) or (192 xor (H and 64)), 8))
   with Ghost;

   procedure Bytes_Of (V, M, H : Unsigned_16; A, B : Unsigned_8)
   with
     Ghost,
     Pre  =>
       M = (if V > 127 then 65535 else 0)
       and H = (if V > 2047 then 65535 else 0)
       and (Unsigned_16 (A) or Shift_Left (Unsigned_16 (B), 8))
           = Tail_Word (V, M, H),
     Post =>
       Natural (A) = Digit (Natural (V), 0)
       and Natural (B) = Digit (Natural (V), 1)
   is
   begin
      pragma
        Assert
          (A
             = (if V < 128
                then Unsigned_8'Mod (V)
                else 128 + Unsigned_8'Mod (V mod 64)));
      pragma
        Assert
          (B
             = (if V < 2048
                then 192 + Unsigned_8'Mod (V / 64)
                else 128 + Unsigned_8'Mod ((V / 64) mod 64)));
      if V < 128 then
         pragma Assert (Natural (A) = Natural (V));
      else
         pragma Assert (Natural (A) = 128 + Natural (V mod 64));
         pragma Assert (Natural (V mod 64) = Natural (V) mod 64);
      end if;
      if V < 2048 then
         pragma Assert (Natural (B) = 192 + Natural (V / 64));
      else
         pragma Assert (Natural (B) = 128 + Natural ((V / 64) mod 64));
      end if;
   end Bytes_Of;

   function Last_Two (X, M, H : Words) return Bytes is
      Multi               : constant Bytes := B (M);
      Triple              : constant Bytes := B (H);
      Last, Middle, Pairs : Bytes;
   begin
      Last :=
        (B (X) and B (Words'(others => 127)))
        or (Multi and B (Words'(others => 128)));
      pragma
        Assert
          (for all I in Words'Range =>
             Word_At (Last, I) = ((X (I) and 127) or (M (I) and 128)));
      Last :=
        Last
        and (B (Words'(others => 65535))
             xor (Multi and B (Words'(others => 64))));
      pragma
        Assert
          (for all I in Words'Range =>
             Word_At (Last, I)
             = (((X (I) and 127) or (M (I) and 128))
                and (65535 xor (M (I) and 64))));
      Middle :=
        (B (Right (X, 6)) and B (Words'(others => 63)))
        or (B (Words'(others => 192))
            xor (Triple and B (Words'(others => 64))));
      pragma
        Assert
          (for all I in Words'Range =>
             Word_At (Middle, I)
             = ((Shift_Right (X (I), 6) and 63) or (192 xor (H (I) and 64))));
      Pairs := Last or B (Left (W (Middle), 8));
      pragma
        Assert
          (for all I in Words'Range =>
             Word_At (Pairs, I) = Tail_Word (X (I), M (I), H (I)));
      for I in Words'Range loop
         Bytes_Of (X (I), M (I), H (I), Pairs (2 * I), Pairs (2 * I + 1));
         pragma
           Loop_Invariant
             (for all J in 0 .. I =>
                Natural (Pairs (2 * J)) = Digit (Code (X, J), 0)
                and Natural (Pairs (2 * J + 1)) = Digit (Code (X, J), 1));
      end loop;
      return Pairs;
   end Last_Two;

   function Leads (X : Words) return Words is
      Y : constant Words := W (B (Right (X, 12)) or B (Words'(others => 224)));
   begin
      pragma
        Assert
          (for all I in Words'Range =>
             Y (I) = (Shift_Right (X (I), 12) or 224));
      return Y;
   end Leads;

   --  Pack the eight flags into one bit per word. With triples keep
   --  two bits per word and split the mask into two four-word keys.
   function Short_Key (X, M : Words) return Pack_Key is
      Y    : constant Bytes := Pack (M, M);
      Bits : constant Unsigned_16 := Unsigned_16 (Mask (Y));
      K    : constant Pack_Key := Natural (Bits and 255);
   begin
      for J in Words'Range loop
         pragma Assert ((Y (J) >= 128) = (X (J) >= 128));
         pragma Assert (Flag (K, J) = (Y (J) >= 128));
         pragma Assert (Pack_Width (K, True, J) = Width (Code (X, J)));
      end loop;
      return K;
   end Short_Key;

   procedure Long_Keys (X, M, H : Words; K1, K2 : out Pack_Key) is
      Y    : constant Bytes :=
        (B (M) and B (Words'(others => 255)))
        or (B (H) and B (Words'(others => 16#FF00#)));
      Bits : constant Unsigned_16 := Unsigned_16 (Mask (Y));
   begin
      pragma
        Assert
          (for all I in Words'Range =>
             Word_At (Y, I) = ((M (I) and 255) or (H (I) and 16#FF00#)));
      pragma
        Assert
          (for all I in Words'Range => (Y (2 * I) >= 128) = (X (I) >= 128));
      pragma
        Assert
          (for all I in Words'Range =>
             (Y (2 * I + 1) >= 128) = (X (I) >= 2048));
      K1 := Natural (Bits and 255);
      K2 := Natural (Shift_Right (Bits, 8));
      for J in Words'Range loop
         pragma Assert ((Y (2 * J) >= 128) = (X (J) >= 128));
         pragma Assert ((Y (2 * J + 1) >= 128) = (X (J) >= 2048));
         pragma
           Assert
             (Flag ((if J < 4 then K1 else K2), 2 * (J mod 4))
                = (Y (2 * J) >= 128));
         pragma
           Assert
             (Flag ((if J < 4 then K1 else K2), 2 * (J mod 4) + 1)
                = (Y (2 * J + 1) >= 128));
         pragma
           Assert
             (Pack_Width ((if J < 4 then K1 else K2), False, J mod 4)
                = Width (Code (X, J)));
      end loop;
   end Long_Keys;
end FS_Codecs.UTF16_Lanes;
