package body SPARK_SIMD.AVX2
  with SPARK_Mode
is
   --  GCC combines these fixed-offset copies into one unaligned 32-byte
   --  load. Two separate 16-byte loads spilled both halves.
   function Load (X : Chunk) return Pair is
      R : Pair := Empty;
   begin
      for I in Lane loop
         R (0) (I) := Character'Pos (X (I + 1));
         R (1) (I) := Character'Pos (X (I + 17));
         pragma
           Loop_Invariant
             (for all J in Lane range 0 .. I =>
                R (0) (J) = Character'Pos (X (J + 1))
                and R (1) (J) = Character'Pos (X (J + 17)));
      end loop;
      return R;
   end Load;

   function Store (X : Pair) return Chunk
   is (Octets'(Store (X (0))) & Octets'(Store (X (1))));

   function "or" (X, Y : Pair) return Pair is
      R : constant Pair := Bit_Or (X, Y);
   begin
      for H in Half loop
         pragma
           Assert
             (for all I in Lane =>
                (R (H) (I) = 0) = (X (H) (I) = 0 and Y (H) (I) = 0));
         pragma Assert ((R (H) = Zero) = (X (H) = Zero and Y (H) = Zero));
      end loop;
      return R;
   end "or";

   function Fold_Or (X : Pair) return Bytes is
   begin
      return X (0) or X (1);
   end Fold_Or;

   --  The mask removes the adjacent bits introduced by the word shift.
   function High_Nibbles (X : Pair) return Pair is
      R : constant Pair := Right (X, 4) and Pair'(others => (others => 15));
   begin
      for H in Half loop
         for I in Lane loop
            pragma Assert (R (H) (I) = Shift_Right (X (H) (I), 4));
         end loop;
      end loop;
      return R;
   end High_Nibbles;
end SPARK_SIMD.AVX2;
