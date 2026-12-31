with Interfaces; use Interfaces;

package body FS_Codecs.UTF8_Transfer
  with SPARK_Mode
is

   --  Only the last pair can end at offset 16. Its lead check and
   --  the validated continuation suffice without looking past X.
   procedure Identify (S : String; I : Natural; X : Bytes; A, B : Natural)
   with
     Pre  =>
       Ready (S, I)
       and then Loaded (S, I, X)
       and then Segment (X, A, B)
       and then A < S'Length - I
       and then Boundary (S, Position (I + A)),
     Post =>
       B <= S'Length - I
       and then Next (S, Position (I + A)) = B - A
       and then Boundary (S, Position (I + B))
   is
      F : constant Offset := Position (I + A);
      L : constant Offset := Position (S'Length);
   begin
      pragma Assert (A <= 14);
      pragma Assert (Valid_At (S, F) and Valid_At (S, F + 1));
      pragma Assert (if A <= 13 and F + 2 <= L then Valid_At (S, F + 2));
      pragma Assert (if A <= 12 and F + 3 <= L then Valid_At (S, F + 3));
      pragma Assert (X (A) = Raw (S, F));
      pragma Assert (if A + 1 < 16 then X (A + 1) = Raw (S, F + 1));
      pragma Assert (if A + 2 < 16 then X (A + 2) = Raw (S, F + 2));
      pragma Assert (if A + 3 < 16 then X (A + 3) = Raw (S, F + 3));
      pragma Assert (Next (S, F) = B - A);
   end Identify;

   --  A is a final continuation, or an ASCII byte paired with zero.
   --  Only in those cases can the shifted fields be added directly.
   procedure Merge (A, B : Octet)
   with
     Pre  => Trail (A) or (A < 128 and B = 0),
     Post =>
       Natural (Pair (A, B))
       = (Natural (A) mod 128) + (Natural (B) mod 64) * 64
   is
   begin
      pragma
        Assert
          (Pair (A, B)
             = Unsigned_16 (A mod 128) + Unsigned_16 (B mod 64) * 64);
      pragma
        Assert
          (Natural (Unsigned_16 (B mod 64) * 64) = (Natural (B) mod 64) * 64);
   end Merge;

   procedure Arithmetic (A, B, C, D : Octet; W : Size)
   with
     Pre  => Width (Canon (A), Canon (B), Canon (C), Canon (D)) = W,
     Post =>
       (declare
          V : constant Natural := Number (A, B, C, D, W);
        begin
          (if W = 4
           then
             V in 65536 .. 16#10FFFF#
             and then V
                      = (Natural (Pair (B, A)) mod 512)
                        * 4096
                        + Natural (Pair (D, C))
           else
             V not in 16#D800# .. 16#DFFF#
             and then V
                      = (case W is
                           when 1      => Natural (Pair (A, 0)),
                           when 2      => Natural (Pair (B, A)),
                           when others =>
                             (Natural (Pair (A, 0)) mod 16)
                             * 4096
                             + Natural (Pair (C, B)))))
   is
      V : constant Natural := Number (A, B, C, D, W);
   begin
      case W is
         when 1 =>
            Merge (A, 0);

         when 2 =>
            Merge (B, A);
            pragma Assert (Natural (A) mod 32 = Natural (A) mod 64);
            pragma Assert (Natural (B) mod 128 = Natural (B) mod 64);
            pragma Assert (V = Natural (Pair (B, A)));

         when 3 =>
            Merge (C, B);
            pragma Assert (Natural (C) mod 128 = Natural (C) mod 64);
            pragma Assert (Natural (Pair (A, 0)) mod 16 = Natural (A) mod 16);

         when 4 =>
            Merge (B, A);
            Merge (D, C);
            pragma Assert (Natural (D) mod 128 = Natural (D) mod 64);
            pragma Assert (Natural (A) mod 64 = 48 + Natural (A) mod 8);
            pragma Assert (Natural (B) mod 128 = Natural (B) mod 64);
            pragma Assert (Natural (B) mod 64 < 64 and Natural (A) mod 8 < 8);
            pragma
              Assert
                (Natural (Pair (B, A)) mod 512
                   = (Natural (A) mod 8) * 64 + Natural (B) mod 64);
            pragma
              Assert (Natural (A) in 240 .. 244 and Natural (B) in 128 .. 191);
            pragma Assert (if A = 240 then Natural (B) >= 144);
            pragma Assert (if A = 244 then Natural (B) < 144);
            pragma Assert (V in 65536 .. 16#10FFFF#);
      end case;
   end Arithmetic;

   --  A 12-bit split places two low-part bits in the high surrogate.
   --  Subtracting U+10000 before the split accounts for D7C0 vs D800.
   procedure Surrogates (V, Hi, Lo : Natural)
   with
     Pre  =>
       V in 65536 .. 16#10FFFF#
       and then Lo < 4096
       and then V = (Hi mod 512) * 4096 + Lo,
     Post =>
       16#D7C0# + (Hi mod 512) * 4 + Lo / 1024 = 16#D800# + (V - 65536) / 1024
       and Lo mod 1024 = V mod 1024
   is
   begin
      null;
   end Surrogates;

   procedure Payload
     (S : String; I : Natural; X : Bytes; T : Units; A, B, C, D : Natural)
   with
     Pre  =>
       Loaded (S, I, X)
       and then B <= S'Length - I
       and then B - A in Size
       and then Next (S, Position (I + A)) = B - A
       and then Produced (X, T, A, B, C, D),
     Post => Scalar (S, I, T, 0, A, B, C, D)
   is
      F  : constant Offset := Position (I + A);
      V  : constant Natural := Value (S, F, B - A);
      Lo : constant Natural := Part (X, A, B, 0);
      Hi : constant Natural := Part (X, A, B, 2);
   begin
      pragma Assert (X (A) = Raw (S, F));
      pragma Assert (if B - A >= 2 then X (A + 1) = Raw (S, F + 1));
      pragma Assert (if B - A >= 3 then X (A + 2) = Raw (S, F + 2));
      pragma Assert (if B - A = 4 then X (A + 3) = Raw (S, F + 3));
      pragma
        Assert
          (Width
             (Canon (Raw (S, F)),
              Canon (Raw (S, F + 1)),
              Canon (Raw (S, F + 2)),
              Canon (Raw (S, F + 3)))
             = B - A);
      Arithmetic
        (Raw (S, F), Raw (S, F + 1), Raw (S, F + 2), Raw (S, F + 3), B - A);
      if B - A = 4 then
         pragma Assert (Rev (X, A, B, 3) /= 0);
         pragma Assert (V in 65536 .. 16#10FFFF#);
         pragma Assert (V = (Hi mod 512) * 4096 + Lo);
         pragma Assert (Lo < 4096);
         Surrogates (V, Hi, Lo);
      else
         pragma Assert (V not in 16#D800# .. 16#DFFF#);
         if B - A = 1 then
            pragma Assert (Lo = Natural (Pair (Raw (S, F), 0)) and Hi = 0);
         elsif B - A = 2 then
            pragma
              Assert
                (Lo = Natural (Pair (Raw (S, F + 1), Raw (S, F))) and Hi = 0);
         else
            pragma
              Assert
                (Lo = Natural (Pair (Raw (S, F + 2), Raw (S, F + 1)))
                   and Hi = Natural (Pair (Raw (S, F), 0)));
         end if;
         pragma Assert (V = BMP (X, A, B));
      end if;
   end Payload;

   procedure Trim
     (S    : String;
      I    : Natural;
      X    : Bytes;
      T    : Units;
      P, Q : Stops;
      N    : Group_Size;
      Real : out Positive)
   is
      L : constant Positive := S'Length - I;
   begin
      Real := 1;
      for J in 1 .. N loop
         declare
            A : constant Natural := P (J - 1);
            B : constant Natural := P (J);
         begin
            pragma
              Assert
                (Segment (X, A, B)
                   and Produced (X, T, A, B, Q (J - 1), Q (J)));
            if A < L then
               Identify (S, I, X, A, B);
               Payload (S, I, X, T, A, B, Q (J - 1), Q (J));
               Real := J;
            else
               pragma Assert (X (A) = 0);
               pragma Assert (if B - A >= 2 then X (A + 1) = 0);
               pragma Assert (B = A + 1 and Q (J) = Q (J - 1) + 1);
            end if;
         end;
         pragma Loop_Invariant (if P (J) <= L then Real = J);
         pragma Loop_Invariant (Real <= J and then Run (S, I, T, P, Q, Real));
         pragma
           Loop_Invariant
             (P (Real) = Natural'Min (L, P (J))
                and Q (Real) in 1 .. P (Real)
                and Q (Real) <= 8
                and Q (J) - Q (Real) = P (J) - P (Real));
         pragma
           Loop_Invariant (Boundary (S, Position (I) + Position (P (Real))));
      end loop;
   end Trim;

   procedure Advance
     (S    : String;
      I    : Natural;
      T    : Wide_String;
      O    : Natural;
      Data : Units;
      P, Q : Stops;
      N    : Positive) is
   begin
      for J in reverse 1 .. N loop
         pragma
           Assert (Scalar (S, I, Data, 0, P (J - 1), P (J), Q (J - 1), Q (J)));
         pragma Loop_Invariant (for all H in J - 1 .. N => Q (H) <= Q (N));
      end loop;
      for J in 1 .. N loop
         declare
            A : constant Natural := P (J - 1);
            B : constant Natural := P (J);
            C : constant Natural := Q (J - 1);
            D : constant Natural := Q (J);
         begin
            pragma Assert (Scalar (S, I, Data, 0, A, B, C, D));
            pragma Assert (T (T'First + O + C) = Data (1 + C));
            pragma
              Assert
                (if D - C = 2 then T (T'First + O + C + 1) = Data (2 + C));
            Append (S, T, I + A, O + C, B - A);
         end;
         pragma
           Loop_Invariant
             (P (J) <= S'Length - I
                and then Decoded (S, T, I + P (J), O + Q (J)));
      end loop;
   end Advance;
end FS_Codecs.UTF8_Transfer;
