with FS_Codecs.UTF8_Model; use FS_Codecs.UTF8_Model;

package body FS_Codecs.UTF16_Model.Uniqueness
  with SPARK_Mode
is
   use type Octet;

   --  Two complete UTF-8 scalars ending at the same byte must start
   --  together. The shorter one would otherwise start on a continuation.
   procedure Same_Start (S : String; N : Natural; U, V : Size)
   with
     Pre  =>
       N <= S'Length
       and then U <= N
       and then V <= N
       and then Next (S, Position (N - U)) = U
       and then Next (S, Position (N - V)) = V,
     Post => U = V
   is
   begin
      null;
   end Same_Start;

   procedure Same_Units (S : String; A, B : Wide_String; N, L, R : Natural) is
      U, V : Size;
   begin
      if N > 0 then
         Last_Scalar (S, A, N, L, U);
         Last_Scalar (S, B, N, R, V);
         Same_Start (S, N, U, V);
         Same_Units (S, A, B, N - U, L - Length (U), R - Length (V));
         pragma Assert (L = R);
         pragma Assert (A (A'First + (L - 1)) = B (B'First + (R - 1)));
         pragma
           Assert
             (if U = 4 then A (A'First + (L - 2)) = B (B'First + (R - 2)));
      end if;
   end Same_Units;

   --  A low surrogate at the end forces a pair. Its ten payload bits
   --  and the ten bits of the high surrogate recover the scalar.
   procedure Same_Value
     (T : Wide_String; N : Natural; U, V : Size; X, Y : Natural)
   with
     Pre  =>
       N <= T'Length
       and then Length (U) <= N
       and then Length (V) <= N
       and then Encodes (T, N - Length (U), X, U)
       and then Encodes (T, N - Length (V), Y, V),
     Post => Length (U) = Length (V) and X = Y
   is
   begin
      pragma Assert (Low (T (T'First + (N - 1))) = (U = 4));
      pragma Assert (Low (T (T'First + (N - 1))) = (V = 4));
      if U = 4 then
         pragma Assert ((X - 65536) / 1024 = (Y - 65536) / 1024);
         pragma Assert (X mod 1024 = Y mod 1024);
      end if;
   end Same_Value;

   function Byte_Count (V : Natural) return Size
   is (if V < 128 then 1 elsif V < 2048 then 2 elsif V < 65536 then 3 else 4);

   --  Invert the payload arithmetic for each accepted UTF-8 width.
   --  The lower bounds rule out alternative, overlong spellings.
   procedure Canonical (S : String; F : Offset; W : Size; V : Natural)
   with
     Pre  =>
       F + Position (W) <= Position (S'Length)
       and then Next (S, F) = W
       and then Value (S, F, W) = V,
     Post =>
       W = Byte_Count (V)
       and then (case W is
                   when 1 => Natural (Raw (S, F)) = V,
                   when 2 =>
                     Natural (Raw (S, F)) = 192 + V / 64
                     and Natural (Raw (S, F + 1)) = 128 + V mod 64,
                   when 3 =>
                     Natural (Raw (S, F)) = 224 + V / 4096
                     and Natural (Raw (S, F + 1)) = 128 + (V / 64) mod 64
                     and Natural (Raw (S, F + 2)) = 128 + V mod 64,
                   when 4 =>
                     Natural (Raw (S, F)) = 240 + V / 262144
                     and Natural (Raw (S, F + 1)) = 128 + (V / 4096) mod 64
                     and Natural (Raw (S, F + 2)) = 128 + (V / 64) mod 64
                     and Natural (Raw (S, F + 3)) = 128 + V mod 64)
   is
      A : constant Natural := Natural (Raw (S, F));
      B : constant Natural := Natural (Raw (S, F + 1));
      C : constant Natural := Natural (Raw (S, F + 2));
      D : constant Natural := Natural (Raw (S, F + 3));
   begin
      case W is
         when 1 =>
            pragma Assert (A < 128);

         when 2 =>
            pragma Assert (A in 194 .. 223 and B in 128 .. 191);
            pragma Assert (V = (A - 192) * 64 + B - 128);

         when 3 =>
            pragma
              Assert (A in 224 .. 239 and B in 128 .. 191 and C in 128 .. 191);
            pragma Assert (if A = 224 then B >= 160);
            pragma Assert (V = (A - 224) * 4096 + (B - 128) * 64 + C - 128);
            pragma Assert (V / 64 = (A - 224) * 64 + (B - 128));
            pragma Assert (B = 128 + (V / 64) mod 64);

         when 4 =>
            pragma
              Assert
                (A in 240 .. 244
                   and B in 128 .. 191
                   and C in 128 .. 191
                   and D in 128 .. 191);
            pragma Assert (if A = 240 then B >= 144);
            pragma
              Assert
                (V
                   = (A - 240)
                     * 262144
                     + (B - 128) * 4096
                     + (C - 128) * 64
                     + D
                     - 128);
            pragma
              Assert (V / 64 = (A - 240) * 4096 + (B - 128) * 64 + (C - 128));
            pragma Assert (V / 4096 = (A - 240) * 64 + (B - 128));
            pragma Assert (B = 128 + (V / 4096) mod 64);
            pragma Assert (C = 128 + (V / 64) mod 64);
      end case;
   end Canonical;

   procedure Join (A, B : String; I : Natural; W : Size)
   with
     Pre  =>
       A'Length - I >= W
       and then B'Length - I >= W
       and then A (A'First .. A'First - 1 + I) = B (B'First .. B'First - 1 + I)
       and then Raw (A, Position (I)) = Raw (B, Position (I))
       and then (if W >= 2
                 then Raw (A, Position (I) + 1) = Raw (B, Position (I) + 1))
       and then (if W >= 3
                 then Raw (A, Position (I) + 2) = Raw (B, Position (I) + 2))
       and then (if W = 4
                 then Raw (A, Position (I) + 3) = Raw (B, Position (I) + 3)),
     Post =>
       A (A'First .. A'First - 1 + I + W) = B (B'First .. B'First - 1 + I + W)
   is
   begin
      for J in 0 .. W - 1 loop
         pragma Assert (Raw (A, Position (I + J)) = Raw (B, Position (I + J)));
         pragma Assert (A (A'First + I + J) = B (B'First + I + J));
         pragma
           Loop_Invariant
             (A (A'First .. A'First + I + J) = B (B'First .. B'First + I + J));
      end loop;
   end Join;

   procedure Same_Bytes (T : Wide_String; A, B : String; N, L, R : Natural) is
      U, V : Size;
   begin
      if L > 0 then
         Last_Scalar (A, T, L, N, U);
         pragma Assert (N > 0 and R > 0);
         Last_Scalar (B, T, R, N, V);
         declare
            F : constant Offset := Position (L - U);
            G : constant Offset := Position (R - V);
            X : constant Natural := Value (A, F, U);
            Y : constant Natural := Value (B, G, V);
         begin
            Same_Value (T, N, U, V, X, Y);
            Canonical (A, F, U, X);
            Canonical (B, G, V, Y);
            pragma Assert (U = V);
            Same_Bytes (T, A, B, N - Length (U), L - U, R - V);
            pragma Assert (L = R);
            pragma Assert (Raw (A, F) = Raw (B, G));
            pragma Assert (if U >= 2 then Raw (A, F + 1) = Raw (B, G + 1));
            pragma Assert (if U >= 3 then Raw (A, F + 2) = Raw (B, G + 2));
            pragma Assert (if U = 4 then Raw (A, F + 3) = Raw (B, G + 3));
            Join (A, B, L - U, U);
         end;
      elsif R > 0 then
         --  Zero bytes decode to zero units, but the last scalar of
         --  a nonempty byte string would require at least one unit.
         Last_Scalar (B, T, R, N, V);
      end if;
   end Same_Bytes;
end FS_Codecs.UTF16_Model.Uniqueness;
