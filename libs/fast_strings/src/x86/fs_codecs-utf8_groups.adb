package body FS_Codecs.UTF8_Groups
  with SPARK_Mode
is
   function Chunk (X : Bytes) return Unsigned_16
   with
     Inline_Always,
     Post => (for all J in Lane => Bit (Chunk'Result, J) = Trail (X (J)))
   is
      Y : constant Bytes := Greater ((others => 16#C0#), X);
      A : constant Unsigned_16 := Unsigned_16 (Mask (Y));
   begin
      for J in Lane loop
         pragma Assert ((Y (J) >= 128) = Trail (X (J)));
         pragma Assert (Bit (A, J) = (Y (J) >= 128));
      end loop;
      return A;
   end Chunk;

   function Chunk (S : Octets) return Unsigned_16
   is (Chunk (Load (S)))
   with
     Inline_Always,
     Post =>
       (for all J in Lane =>
          Bit (Chunk'Result, J) = Trail (Character'Pos (S (J + 1))));

   subtype Window is String (1 .. 64);
   function Window_Mask (S : Window) return Unsigned_64
   with Inline_Always, Post => Covers (S, 0, 64, Window_Mask'Result)
   is
      A : constant Unsigned_16 := Chunk (S (1 .. 16));
      B : constant Unsigned_16 := Chunk (S (17 .. 32));
      C : constant Unsigned_16 := Chunk (S (33 .. 48));
      D : constant Unsigned_16 := Chunk (S (49 .. 64));
      R : constant Unsigned_64 :=
        Unsigned_64 (A)
        or Shift_Left (Unsigned_64 (B), 16)
        or Shift_Left (Unsigned_64 (C), 32)
        or Shift_Left (Unsigned_64 (D), 48);
   begin
      for J in 0 .. 63 loop
         case J is
            when 0 .. 15  =>
               pragma Assert (Continuation (R, J) = Bit (A, J));

            when 16 .. 31 =>
               pragma Assert (Continuation (R, J) = Bit (B, J - 16));

            when 32 .. 47 =>
               pragma Assert (Continuation (R, J) = Bit (C, J - 32));

            when 48 .. 63 =>
               pragma Assert (Continuation (R, J) = Bit (D, J - 48));
         end case;
         pragma Assert (Continuation (R, J) = Trail (Raw (S, Position (J))));
         pragma Loop_Invariant (Covers (S, 0, J + 1, R));
      end loop;
      return R;
   end Window_Mask;

   function Window_Mask (S : String; I : Natural) return Unsigned_64 is
      J : constant Positive := S'First + I;
      R : constant Unsigned_64 := Window_Mask (S (J .. J + 63));
   begin
      pragma
        Assert
          (for all H in 0 .. 63 =>
             Raw (S (J .. J + 63), Position (H))
             = Raw (S, Position (I) + Position (H)));
      return R;
   end Window_Mask;

   function Drop (Bits : Unsigned_64; Count : Positive) return Unsigned_64
   is (Shift_Right (Bits, Count));

   function End_Mask (Bits : Unsigned_64) return Unsigned_16 is
      M : constant Unsigned_16 :=
        Shift_Right (Unsigned_16 ((not Bits) and 16#FFFF#), 1);
   begin
      for J in 0 .. 14 loop
         pragma Assert (Bit (M, J) = (not Continuation (Bits, J + 1)));
      end loop;
      return M;
   end End_Mask;

   procedure Lemma_Drop
     (S : String; I, N : Natural; Bits : Unsigned_64; Count : Positive)
   is
      Rest : constant Unsigned_64 := Drop (Bits, Count);
   begin
      for J in 0 .. N - Count - 1 loop
         pragma
           Assert (Continuation (Rest, J) = Continuation (Bits, J + Count));
         pragma
           Assert
             (Continuation (Bits, J + Count)
                = Trail (Raw (S, Position (I) + Position (J + Count))));
         pragma Loop_Invariant (Covers (S, I + Count, J + 1, Rest));
      end loop;
   end Lemma_Drop;

   function End_Mask (X : Bytes) return Unsigned_16 is
      A : constant Unsigned_16 := Chunk (X);
      M : constant Unsigned_16 := Shift_Right (not A, 1);
   begin
      for J in 0 .. 14 loop
         pragma Assert (Bit (M, J) = (not Bit (A, J + 1)));
      end loop;
      return M;
   end End_Mask;

   procedure Split (X : Bytes; M : Unsigned_16; S : Step; P : Stops) is
      K : constant Key := Natural (M and 4095);
   begin
      for J in 0 .. 11 loop
         pragma Assert (Ends (K, J) = Bit (M, J));
      end loop;
      pragma
        Assert (for all J in 0 .. 11 => Ends (K, J) = (not Trail (X (J + 1))));
      for J in 1 .. Count (S.Id) loop
         declare
            A : constant Natural := P (J - 1);
            B : constant Natural := P (J);
         begin
            pragma Assert (B <= 12 and B - A = Gap (K, A));
            pragma Assert (Ends (K, A) = (not Trail (X (A + 1))));
            pragma
              Assert
                (if B - A >= 2 then Ends (K, A + 1) = (not Trail (X (A + 2))));
            pragma
              Assert
                (if B - A >= 3 then Ends (K, A + 2) = (not Trail (X (A + 3))));
            pragma Assert (Segment (X, A, B));
         end;
         pragma
           Loop_Invariant
             (for all H in 1 .. J => Segment (X, P (H - 1), P (H)));
      end loop;
   end Split;

   procedure Uniform (X : Bytes; M : Unsigned_16) is
   begin
      for J in 1 .. 8 loop
         pragma Assert (if (M and 255) = 255 then Bit (M, J - 1));
         pragma Assert (if (M and 255) = 255 then Segment (X, J - 1, J));
         pragma
           Assert
             (if M = 16#2AAA# and X (14) <= 16#DF#
                then Segment (X, 2 * J - 2, 2 * J));
      end loop;
      for J in 1 .. 5 loop
         pragma Assert (if M = 16#4924# then Segment (X, 3 * J - 3, 3 * J));
      end loop;
   end Uniform;

   function Combine (X : Bytes) return Bytes is
      Low  : constant Bytes := B (Words'(others => 127));
      High : constant Bytes := B (Words'(others => 16#3F00#));
      Z    : constant Bytes := (X and Low) or B (Right (W (X and High), 2));
   begin
      return Z;
   end Combine;
end FS_Codecs.UTF8_Groups;
