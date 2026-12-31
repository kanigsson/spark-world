with Interfaces;  use Interfaces;
with UTF8_Lookup; use UTF8_Lookup;

package body UTF8_Blocks
  with SPARK_Mode
is
   function Read (S : String; F : Natural) return Bytes is
      J : constant Positive := S'First + F;
   begin
      return Load (S (J .. J + 15));
   end Read;

   --  Relate lane numbers to source positions in both directions.
   --  The first three lanes may depend on bytes in the preceding block.
   procedure Lemma_Block (S : String; F : Offset; Prev, X : Bytes)
   with
     Ghost,
     Pre  =>
       F <= Position (S'Length)
       and then History (S, F, Prev)
       and then Matches (S, F, X),
     Post =>
       (Checked (S, F + 16) = (Checked (S, F) and Valid_Lanes (Prev, X)))
       and History (S, F + 16, X)
   is
   begin
      pragma
        Assert
          (for all J in Window_Index =>
             Item (Prev, X, J) = At_Byte (S, F + Position (J)));
      pragma
        Assert
          (for all I in Lane =>
             Valid_At (S, F + Position (I)) = Valid_Lane (Prev, X, I));
      for I in Offset range F .. F + 15 loop
         pragma
           Loop_Invariant
             (for all J in Offset range F .. I - 1 =>
                Valid_At (S, J) = Valid_Lane (Prev, X, Integer (J - F)));
         pragma
           Assert (Valid_At (S, I) = Valid_Lane (Prev, X, Integer (I - F)));
      end loop;
      pragma
        Assert
          (Valid_Lanes (Prev, X)
             = (for all I in Offset range F .. F + 15 => Valid_At (S, I)));
   end Lemma_Block;

   function Merge (X, Y : Bytes) return Bytes
   with Inline_Always, Post => (Merge'Result = Zero) = (X = Zero and Y = Zero)
   is
      R : constant Bytes := X or Y;
   begin
      pragma
        Assert (for all I in Lane => (R (I) = 0) = (X (I) = 0 and Y (I) = 0));
      return R;
   end Merge;

   procedure Add (S : String; F : Natural; Prev, X : Bytes; Bad : in out Bytes)
   is
   begin
      Lemma_Block (S, Position (F), Prev, X);
      Bad := Merge (Bad, Errors (Prev, X));
   end Add;

   procedure Skip_ASCII (S : String; F, After : Offset) is
   begin
      pragma
        Assert (for all I in Offset range F .. After - 1 => Valid_At (S, I));
   end Skip_ASCII;

   function ASCII_Only (X : Bytes) return Boolean
   is (for all I in Lane => Canon (X (I)) = 0)
   with Ghost;

   function Plain_Register (X : Bytes) return Boolean
   with Inline_Always, Post => (if Plain_Register'Result then ASCII_Only (X))
   is
      M : constant Integer := Mask (X);
   begin
      return M = 0;
   end Plain_Register;

   function Plain_Block (A, B, C, D : Bytes) return Boolean
   with
     Inline_Always,
     Post =>
       (if Plain_Block'Result
        then
          ASCII_Only (A)
          and ASCII_Only (B)
          and ASCII_Only (C)
          and ASCII_Only (D))
   is
      R : constant Bytes := A or B or C or D;
   begin
      return Plain_Register (R);
   end Plain_Block;

   procedure ASCII_Register (S : String; P : Offset; X : Bytes)
   with
     Ghost,
     Pre  =>
       P <= Position (S'Length)
       and then Matches (S, P, X)
       and then ASCII_Only (X),
     Post => (for all J in Offset range P .. P + 15 => At_Byte (S, J) = 0)
   is
   begin
      for I in Offset range P .. P + 15 loop
         pragma Assert (Canon (X (Integer (I - P))) = At_Byte (S, I));
         pragma
           Loop_Invariant
             (for all J in Offset range P .. I => At_Byte (S, J) = 0);
      end loop;
   end ASCII_Register;

   --  Slice once so GCC can issue four loads from one base address.
   subtype Block is String (1 .. 64);
   procedure Load_Four (S : Block; A, B, C, D : out Bytes)
   with
     Inline_Always,
     Post =>
       Matches (S, 0, A)
       and Matches (S, 16, B)
       and Matches (S, 32, C)
       and Matches (S, 48, D)
   is
   begin
      A := Read (S, 0);
      B := Read (S, 16);
      C := Read (S, 32);
      D := Read (S, 48);
   end Load_Four;

   procedure Inspect
     (S : String; F : Natural; Last, Bad : in out Bytes; Plain : out Boolean)
   is
      J          : constant Positive := S'First + F;
      A, B, C, D : Bytes;
      P          : constant Offset := Position (F)
      with Ghost;
   begin
      Load_Four (S (J .. J + 63), A, B, C, D);
      Plain := Plain_Block (A, B, C, D);
      if not Plain then
         Add (S, F, Last, A, Bad);
         Add (S, F + 16, A, B, Bad);
         Add (S, F + 32, B, C, Bad);
         Add (S, F + 48, C, D, Bad);
         Last := D;
      else
         ASCII_Register (S, P, A);
         ASCII_Register (S, P + 16, B);
         ASCII_Register (S, P + 32, C);
         ASCII_Register (S, P + 48, D);
         pragma
           Assert
             (for all I in Offset range P .. P + 63 => At_Byte (S, I) = 0);
         --  Even an all-ASCII block can expose an unfinished sequence.
         --  One zero register suffices to flush the previous history.
         if not Plain_Register (Last) then
            Add (S, F, Last, Zero, Bad);
            Last := Zero;
            Skip_ASCII (S, P + 16, P + 64);
         else
            pragma
              Assert
                (At_Byte (S, P - 3) = 0
                   and At_Byte (S, P - 2) = 0
                   and At_Byte (S, P - 1) = 0);
            Skip_ASCII (S, P, P + 64);
         end if;
      end if;
   end Inspect;
end UTF8_Blocks;
