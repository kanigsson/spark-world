with FS_Codecs.UTF8_Model; use FS_Codecs.UTF8_Model;

package body FS_Codecs.UTF16_Transfer
  with SPARK_Mode
is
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
end FS_Codecs.UTF16_Transfer;
