package body UTF8_Groups
  with SPARK_Mode
is
   function End_Mask (X : Bytes) return Unsigned_16 is
      Y : constant Bytes := Greater ((others => 16#C0#), X);
      A : constant Unsigned_16 := Unsigned_16 (Mask (Y));
      M : constant Unsigned_16 := Shift_Right (not A, 1);
   begin
      for J in 0 .. 14 loop
         pragma Assert ((Y (J + 1) >= 128) = Trail (X (J + 1)));
         pragma Assert (Bit (A, J + 1) = (Y (J + 1) >= 128));
         pragma Assert (Bit (M, J) = (not Bit (A, J + 1)));
         pragma Assert (Bit (M, J) = (not Trail (X (J + 1))));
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
end UTF8_Groups;
