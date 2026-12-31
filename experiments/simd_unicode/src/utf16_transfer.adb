with UTF8_Model; use UTF8_Model;

package body UTF16_Transfer
  with SPARK_Mode
is
   --  Reassemble the scalar independently of the SIMD operations.
   procedure Restore (A, B, C, D : Octet; V : Unit_Value)
   with
     Pre  =>
       BMP (V)
       and then (if V < 128
                 then Natural (A) = V
                 elsif V < 2048
                 then
                   Natural (A) = 192 + V / 64 and Natural (B) = 128 + V mod 64
                 else
                   Natural (A) = 224 + V / 4096
                   and Natural (B) = 128 + (V / 64) mod 64
                   and Natural (C) = 128 + V mod 64),
     Post =>
       UTF8_Model.Width (Canon (A), Canon (B), Canon (C), Canon (D))
       = Width (V)
       and then Number (A, B, C, D, Width (V)) = V
   is
   begin
      if V >= 2048 then
         pragma Assert (Natural (A) in 224 .. 239);
         pragma Assert (if Natural (A) = 224 then Natural (B) >= 160);
         pragma Assert (if Natural (A) = 237 then Natural (B) < 160);
         pragma
           Assert (V = (V / 4096) * 4096 + ((V / 64) mod 64) * 64 + V mod 64);
      end if;
   end Restore;

   procedure Single (S : Wide_String; I : Natural; T : String; O, L : Natural)
   is
      F : constant Offset := Position (O);
      V : constant Unit_Value := Unit_At (S, I);
      W : constant Size := Width (V);
   begin
      Restore (Raw (T, F), Raw (T, F + 1), Raw (T, F + 2), Raw (T, F + 3), V);
      pragma Assert (Next (T, F) = W);
      pragma Assert (Value (T, F, W) = V);
      Append (T, S, O, I, W);
   end Single;

   procedure Restore_Pair (A, B, C, D : Octet; V : Natural)
   with
     Pre  =>
       V in 65536 .. 16#10FFFF#
       and then Natural (A) = 240 + V / 262144
       and then Natural (B) = 128 + (V / 4096) mod 64
       and then Natural (C) = 128 + (V / 64) mod 64
       and then Natural (D) = 128 + V mod 64,
     Post =>
       UTF8_Model.Width (Canon (A), Canon (B), Canon (C), Canon (D)) = 4
       and then Number (A, B, C, D, 4) = V
   is
   begin
      pragma Assert (Natural (A) in 240 .. 244);
      pragma Assert (if Natural (A) = 240 then Natural (B) >= 144);
      pragma Assert (if Natural (A) = 244 then Natural (B) < 144);
      pragma
        Assert
          (V
             = (V / 262144)
               * 262144
               + ((V / 4096) mod 64) * 4096
               + ((V / 64) mod 64) * 64
               + V mod 64);
   end Restore_Pair;

   procedure Pair (S : Wide_String; I : Natural; T : String; O, V : Natural) is
      F : constant Offset := Position (O);
   begin
      Restore_Pair
        (Raw (T, F), Raw (T, F + 1), Raw (T, F + 2), Raw (T, F + 3), V);
      pragma Assert (Next (T, F) = 4);
      pragma Assert (Value (T, F, 4) = V);
      pragma Assert (Encodes (S, I, V, 4));
      Append (T, S, O, I, 4);
   end Pair;

   procedure Advance
     (S     : Wide_String;
      I     : Natural;
      T     : String;
      O     : Natural;
      X     : Words;
      F     : Natural;
      Pairs : Boolean;
      P     : Stops;
      Data  : Octets;
      N     : Positive) is
   begin
      for J in 1 .. Group_Length (Pairs) loop
         declare
            A : constant Natural := P (J - 1);
            L : constant Natural := P (J);
            V : constant Unit_Value := Code (X, F + (J - 1));
         begin
            pragma Assert (Emitted (Data, A, L, V) and L <= N);
            pragma Assert (V = Unit_At (S, I + F + (J - 1)));
            pragma Assert (T (T'First + O + (L - 1)) = Data (L));
            pragma
              Assert
                (if V >= 128 then T (T'First + O + (L - 2)) = Data (L - 1));
            pragma
              Assert (if V >= 2048 then T (T'First + O + A) = Data (A + 1));
            Single (S, I + F + (J - 1), T, O + A, O + L);
         end;
         pragma
           Loop_Invariant
             (P (J) <= N and then Decoded (T, S, O + P (J), I + F + J));
      end loop;
   end Advance;

   procedure Plain_Run (S : Wide_String; T : String; I : Natural; N : Positive)
   is
   begin
      for J in 0 .. N - 1 loop
         pragma Assert (Wide_Character'Pos (S (S'First + I + J)) < 128);
         pragma
           Assert
             (Character'Pos (T (T'First + I + J))
                = Wide_Character'Pos (S (S'First + I + J)));
         Single (S, I + J, T, I + J, I + J + 1);
         pragma Loop_Invariant (Decoded (T, S, I + J + 1, I + J + 1));
      end loop;
   end Plain_Run;
end UTF16_Transfer;
