package body VCDIFF.Wire
  with SPARK_Mode
is
   function Pack (N : Number) return String
   is (declare
         A : constant Character := Octet (N mod 128);
         B : constant Character := Octet (128 + (N / 128) mod 128);
         C : constant Character := Octet (128 + (N / 16_384) mod 128);
         D : constant Character := Octet (128 + N / 2_097_152);
       begin
         (if N < 128
          then [1 => A]
          elsif N < 16_384
          then [B, A]
          elsif N < 2_097_152
          then [C, B, A]
          else [D, C, B, A]));

   function Digit (S : String; Pos : Positive; Offset : Natural) return Natural
   is (if Pos <= S'Last - Offset
       then Character'Pos (S (Pos + Offset))
       else 128)
   with
     Pre  => Safe (S) and Pos >= S'First and Offset <= 3,
     Post => Digit'Result <= 255;

   function Read (S : String; Pos : Positive) return Integer_Field
   is (declare
         A : constant Natural := Digit (S, Pos, 0);
         B : constant Natural := Digit (S, Pos, 1);
         C : constant Natural := Digit (S, Pos, 2);
         D : constant Natural := Digit (S, Pos, 3);
       begin
         (if A < 128
          then (A, 1)
          elsif B < 128
          then ((A - 128) * 128 + B, 2)
          elsif C < 128
          then ((A - 128) * 16_384 + (B - 128) * 128 + C, 3)
          elsif D < 128
          then
            ((A - 128) * 2_097_152 + (B - 128) * 16_384 + (C - 128) * 128 + D,
             4)
          else (0, 0)));

   procedure Lemma_Same_Read (A, B : String; Pos : Positive) is null;
   procedure Lemma_Read_Pack (S : String; Pos : Positive; N : Number) is
   begin
      for K in 1 .. Pack (N)'Length loop
         pragma
           Loop_Invariant
             (for all J in 1 .. K - 1 =>
                Digit (S, Pos, J - 1) = Character'Pos (Pack (N) (J)));
         pragma Assert (Digit (S, Pos, K - 1) = Character'Pos (Pack (N) (K)));
      end loop;
      case Pack (N)'Length is
         when 1      =>
            pragma Assert (Read (S, Pos) = (N, 1));

         when 2      =>
            pragma Assert (Read (S, Pos) = (N, 2));

         when 3      =>
            pragma Assert (Read (S, Pos) = (N, 3));

         when others =>
            pragma Assert (Read (S, Pos) = (N, 4));
      end case;
   end Lemma_Read_Pack;
end VCDIFF.Wire;
