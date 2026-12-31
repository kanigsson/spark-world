with FS_Codecs.UTF8_Blocks;  use FS_Codecs.UTF8_Blocks;
with FS_Codecs.Vectors.AVX2; use FS_Codecs.Vectors.AVX2;

package body FS_Codecs.UTF8_Lookup.AVX2
  with SPARK_Mode
is

   function Upper (X : Pair) return Pair
   with
     Inline_Always,
     Post =>
       (for all H in Half =>
          (for all I in Lane => Upper'Result (H) (I) = Hi (X (H) (I))))
   is
      R : constant Pair := Right_Four (X) and Pair'(others => Nibble);
   begin
      for H in Half loop
         for I in Lane loop
            pragma Assert (R (H) (I) = Hi (X (H) (I)));
         end loop;
      end loop;
      return R;
   end Upper;

   function Flags (C, D : Pair) return Pair
   with
     Inline_Always,
     Post =>
       (for all H in Half =>
          (for all I in Lane =>
             Flags'Result (H) (I) = Lookup (C (H) (I), D (H) (I))))
   is
   begin
      return
        Shuffle (Pair'(others => High_Lead), Upper (C))
        and Shuffle (Pair'(others => Low_Lead), C and Pair'(others => Nibble))
        and Shuffle (Pair'(others => High_Next), Upper (D));
   end Flags;

   function Required (A, B : Pair) return Pair
   with
     Inline_Always,
     Post =>
       (for all H in Half =>
          (for all I in Lane =>
             Required'Result (H) (I) = Due (A (H) (I), B (H) (I))))
   is
   begin
      return
        (Saturating_Sub (B, (others => (others => 16#60#)))
         or Saturating_Sub (A, (others => (others => 16#70#))))
        and Pair'(others => (others => 128));
   end Required;

   --  Each half needs the preceding half for its first three lanes.
   --  A single permutation supplies both histories for all three shifts.
   function Errors (Prev, X : Pair) return Pair
   with
     Inline_Always,
     Post =>
       (Errors'Result = Empty)
       = (Valid_Lanes (Prev (1), X (0)) and Valid_Lanes (X (0), X (1)))
   is
      Prior : constant Pair := Bridge (Prev, X);
      P1    : constant Pair := Previous (X, Prior, 1);
      P2    : constant Pair := Previous (X, Prior, 2);
      P3    : constant Pair := Previous (X, Prior, 3);
      R     : constant Pair := Flags (P1, X) xor Required (P3, P2);
   begin
      Check_Half (Prev (1), X (0), P1 (0), P2 (0), P3 (0), R (0));
      Check_Half (X (0), X (1), P1 (1), P2 (1), P3 (1), R (1));
      return R;
   end Errors;

   function Merge (X, Y : Pair) return Pair
   with
     Inline_Always,
     Post => (Merge'Result = Empty) = (X = Empty and Y = Empty)
   is
      R : constant Pair := X or Y;
   begin
      for H in Half loop
         pragma
           Assert
             (for all I in Lane =>
                (R (H) (I) = 0) = (X (H) (I) = 0 and Y (H) (I) = 0));
         pragma Assert ((R (H) = Zero) = (X (H) = Zero and Y (H) = Zero));
      end loop;
      return R;
   end Merge;

   function Active (S : String; F : Offset; Prev, Bad : Pair) return Boolean
   is (History (S, F, Prev (1)) and ((Bad = Empty) = Checked (S, F)))
   with Ghost;

   function Plain_Pair (X : Pair) return Boolean
   with
     Inline_Always,
     Post =>
       (if Plain_Pair'Result then ASCII_Only (X (0)) and ASCII_Only (X (1)))
   is
   begin
      return Test_Zero (X, (others => (others => 128))) /= 0;
   end Plain_Pair;

   function Plain_Block (S : String; F : Natural; A, B : Pair) return Boolean
   with
     Inline_Always,
     Pre  =>
       S'Length - F >= 64
       and then Matches (S, Position (F), A (0))
       and then Matches (S, Position (F) + 16, A (1))
       and then Matches (S, Position (F) + 32, B (0))
       and then Matches (S, Position (F) + 48, B (1)),
     Post =>
       (if Plain_Block'Result
        then
          (for all I in Offset range Position (F) .. Position (F) + 63 =>
             At_Byte (S, I) = 0))
   is
      P : constant Offset := Position (F)
      with Ghost;
   begin
      if Plain_Pair (A or B) then
         ASCII_Register (S, P, A (0));
         ASCII_Register (S, P + 16, A (1));
         ASCII_Register (S, P + 32, B (0));
         ASCII_Register (S, P + 48, B (1));
         return True;
      end if;
      return False;
   end Plain_Block;

   function Update
     (S : String; F : Natural; Prev, A, B, Bad : Pair) return Pair
   with
     Inline_Always,
     Pre  =>
       S'Length - F >= 64
       and then Active (S, Position (F), Prev, Bad)
       and then Matches (S, Position (F), A (0))
       and then Matches (S, Position (F) + 16, A (1))
       and then Matches (S, Position (F) + 32, B (0))
       and then Matches (S, Position (F) + 48, B (1)),
     Post => Active (S, Position (F) + 64, B, Update'Result)
   is
      P : constant Offset := Position (F)
      with Ghost;
   begin
      Lemma_Block (S, P, Prev (1), A (0));
      Lemma_Block (S, P + 16, A (0), A (1));
      Lemma_Block (S, P + 32, A (1), B (0));
      Lemma_Block (S, P + 48, B (0), B (1));
      return Merge (Bad, Merge (Errors (Prev, A), Errors (A, B)));
   end Update;

   subtype Block is String (1 .. 64);
   subtype Chunk is String (1 .. 32);
   --  GCC combines these fixed-offset byte copies into one unaligned
   --  32-byte load. Two separate 16-byte loads spilled both halves.
   function Load_Pair (S : Chunk) return Pair
   with
     Inline_Always,
     Post =>
       Matches (S, 0, Load_Pair'Result (0))
       and Matches (S, 16, Load_Pair'Result (1))
   is
      R : Pair := Empty;
   begin
      for I in Lane loop
         R (0) (I) := Character'Pos (S (I + 1));
         R (1) (I) := Character'Pos (S (I + 17));
         pragma
           Loop_Invariant
             (for all J in Lane range 0 .. I =>
                Canon (R (0) (J)) = At_Byte (S, Position (J))
                and Canon (R (1) (J)) = At_Byte (S, 16 + Position (J)));
      end loop;
      return R;
   end Load_Pair;

   procedure ASCII_Chunk (S : Prefix; P : Natural; X : Pair)
   with
     Ghost,
     Pre  =>
       P <= 224
       and then Matches (S, Position (P), X (0))
       and then Matches (S, Position (P) + 16, X (1)),
     Post =>
       (if ASCII_Only (X (0)) and ASCII_Only (X (1))
        then (for all J in P + 1 .. P + 32 => S (J) <= ASCII.DEL))
   is
   begin
      if ASCII_Only (X (0)) and ASCII_Only (X (1)) then
         ASCII_Register (S, Position (P), X (0));
         ASCII_Register (S, Position (P) + 16, X (1));
         for J in P + 1 .. P + 32 loop
            pragma Assert (At_Byte (S, Position (J - 1)) = 0);
            pragma Assert (S (J) <= ASCII.DEL);
            pragma
              Loop_Invariant (for all K in P + 1 .. J => S (K) <= ASCII.DEL);
         end loop;
      end if;
   end ASCII_Chunk;

   --  One VPTEST covers the high bits of all eight vectors.
   function Plain_Prefix (S : Prefix) return Boolean is
      Acc : Pair := Empty;
      X   : Pair;
   begin
      for I in 0 .. 7 loop
         pragma Loop_Optimize (Unroll);
         declare
            P : constant Natural := 32 * I;
         begin
            X := Load_Pair (S (P + 1 .. P + 32));
            Acc := Acc or X;
            ASCII_Chunk (S, P, X);
         end;
         pragma
           Loop_Invariant
             (if ASCII_Only (Acc (0)) and ASCII_Only (Acc (1))
                then (for all J in 1 .. (I + 1) * 32 => S (J) <= ASCII.DEL));
      end loop;
      return Plain_Pair (Acc);
   end Plain_Prefix;

   procedure Read_Two (S : Block; A, B : out Pair)
   with
     Inline_Always,
     Post =>
       Matches (S, 0, A (0))
       and Matches (S, 16, A (1))
       and Matches (S, 32, B (0))
       and Matches (S, 48, B (1))
   is
   begin
      A := Load_Pair (S (1 .. 32));
      B := Load_Pair (S (33 .. 64));
   end Read_Two;

   procedure Inspect (S : String; Good, Plain : out Boolean) is
      A, B, R : Pair;
   begin
      Read_Two (S, A, B);
      Plain := Plain_Block (S, 0, A, B);
      if Plain then
         Skip_ASCII (S, 0, 64);
         Good := True;
      else
         R := Update (S, 0, Empty, A, B, Empty);
         Good := Test_Zero (R, R) /= 0;
      end if;
   end Inspect;

   procedure Scan (S : String; F : in out Natural; Last, Bad : in out Bytes) is
      Prev : Pair := (Zero, Last);
      --  Keep the running OR in a YMM register between iterations.
      Acc  : Register := Hold ((Bad, Zero));
   begin
      while S'Length - F >= 64 loop
         pragma Loop_Invariant (F in F'Loop_Entry .. S'Length);
         pragma Loop_Invariant (Active (S, Position (F), Prev, Value (Acc)));
         pragma Loop_Variant (Increases => F);
         declare
            J    : constant Positive := S'First + F;
            A, B : Pair;
         begin
            Read_Two (S (J .. J + 63), A, B);
            --  An ASCII block can still expose a missing continuation.
            if Plain_Block (S, F, A, B) and then Plain_Pair (Prev) then
               pragma
                 Assert
                   (At_Byte (S, Position (F) - 3) = 0
                      and At_Byte (S, Position (F) - 2) = 0
                      and At_Byte (S, Position (F) - 1) = 0);
               Skip_ASCII (S, Position (F), Position (F) + 64);
            else
               Acc := Hold (Update (S, F, Prev, A, B, Value (Acc)));
            end if;
            Prev := B;
            F := F + 64;
         end;
      end loop;
      Last := Prev (1);
      Bad := Value (Acc) (0) or Value (Acc) (1);
      pragma
        Assert
          (for all I in Lane =>
             (Bad (I) = 0)
             = (Value (Acc) (0) (I) = 0 and Value (Acc) (1) (I) = 0));
   end Scan;
end FS_Codecs.UTF8_Lookup.AVX2;
