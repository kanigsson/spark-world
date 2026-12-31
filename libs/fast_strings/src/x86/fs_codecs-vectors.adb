package body FS_Codecs.Vectors
  with SPARK_Mode
is
   function Join is new Ada.Unchecked_Conversion (Bytes, Words);

   function Split is new Ada.Unchecked_Conversion (Words, Bytes);

   function As_Longs is new Ada.Unchecked_Conversion (Bytes, Longs);

   --  Convert a value to the required alignment before reinterpreting
   --  it. Callers may supply slices starting at any address. Unrolling
   --  the assertions gives the prover one constant bit offset at a time.
   function Load (X : Octets) return Bytes is
      type Aligned is new String (1 .. Bytes'Length) with Alignment => 16;
      function Convert is new Ada.Unchecked_Conversion (Aligned, Bytes);
      R : constant Bytes := Convert (Aligned (X));
   begin
      for I in R'Range loop
         pragma Assert (R (I) = Character'Pos (X (I + 1)));
      end loop;
      return R;
   end Load;

   function Store (X : Bytes) return Octets is
      function Convert is new Ada.Unchecked_Conversion (Bytes, Octets);
   begin
      return Convert (X);
   end Store;

   function From_Units (X : Units) return Words
   with
     Inline_Always,
     Post =>
       (for all I in Words'Range =>
          From_Units'Result (I) = Wide_Character'Pos (X (I + 1)))
   is
      type Aligned is new Wide_String (1 .. Words'Length) with Alignment => 16;
      function Convert is new Ada.Unchecked_Conversion (Aligned, Words);
      R : constant Words := Convert (Aligned (X));
   begin
      for I in R'Range loop
         pragma Assert (R (I) = Wide_Character'Pos (X (I + 1)));
      end loop;
      return R;
   end From_Units;

   function As_Bytes (X : Words) return Bytes
   with
     Inline_Always,
     Post => (for all I in Words'Range => Word_At (As_Bytes'Result, I) = X (I))
   is
   begin
      return Split (X);
   end As_Bytes;

   --  Convert freshly loaded words directly. A register round trip here
   --  makes GCC spill the input before the UTF-16 comparisons.
   function Load (X : Units) return Bytes
   is (As_Bytes (From_Units (X)));

   function To_Units (X : Words) return Units
   with
     Inline_Always,
     Post =>
       (for all I in Words'Range =>
          Wide_Character'Pos (To_Units'Result (I + 1)) = Integer (X (I)))
   is
      function Convert is new Ada.Unchecked_Conversion (Words, Units);
      R : constant Units := Convert (X);
   begin
      for I in X'Range loop
         pragma Assert (Wide_Character'Pos (R (I + 1)) = Integer (X (I)));
      end loop;
      return R;
   end To_Units;

   function Store (X : Bytes) return Units
   is (To_Units (W (X)));

   function W (X : Bytes) return Words
   is (Join (X));

   --  For SIMD results the native view keeps the shift and mask in
   --  registers. With As_Bytes (X) alone GCC spills each shifted vector
   --  and reloads its halves separately in the UTF-8 lookup loop.
   function B (X : Words) return Bytes
   is (As_Bytes (View (Native (X))));

   function L (X : Bytes) return Longs
   is (As_Longs (X));

   function "and" (X, Y : Bytes) return Bytes
   is (B (Bit_And (L (X), L (Y))));

   function "or" (X, Y : Bytes) return Bytes
   is (B (Bit_Or (L (X), L (Y))));

   function "xor" (X, Y : Bytes) return Bytes
   is (B (Bit_Xor (L (X), L (Y))));

   function All_Zero (X : Bytes) return Boolean
   is (Test_Zero (L (X), L (X)) /= 0);

   function Previous (X, Prev : Bytes; Count : Lookback) return Bytes is
      N : constant Integer := 8 * (16 - Count);
      R : constant Bytes := B (Align (L (X), L (Prev), N));
   begin
      pragma Assert (N / 8 = 16 - Count);
      pragma
        Assert
          (for all I in Lane =>
             R (I)
             = (if I + N / 8 < 16
                then Prev (I + N / 8)
                else X (I + N / 8 - 16)));
      return R;
   end Previous;
end FS_Codecs.Vectors;
