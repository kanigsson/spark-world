with Vectors;     use Vectors;
with Layouts;     use Layouts;
with UTF16_Lanes; use UTF16_Lanes;
with UTF16_Model; use UTF16_Model;
with UTF16_Pack;  use UTF16_Pack;

package UTF16_Transfer
  with SPARK_Mode, Ghost, Always_Terminates
is
   function Unit_At (S : Wide_String; I : Natural) return Unit_Value
   is (Wide_Character'Pos (S (S'First + I)))
   with Pre => I < S'Length;

   procedure Single (S : Wide_String; I : Natural; T : String; O, L : Natural)
   with
     Pre  =>
       I < S'Length
       and then O <= T'Length
       and then Decoded (T, S, O, I)
       and then Emitted (T, O, L, Unit_At (S, I)),
     Post => L <= T'Length and then Decoded (T, S, L, I + 1);

   function Supplementary (S : Wide_String; I : Natural) return Natural
   is (65536
       + (Unit_At (S, I) - 16#D800#) * 1024
       + (Unit_At (S, I + 1) - 16#DC00#))
   with
     Pre =>
       S'Length - I >= 2
       and then High (S (S'First + I))
       and then Low (S (S'First + I + 1));

   function Four (T : String; O, V : Natural) return Boolean
   is (T'Length - O >= 4
       and then V in 65536 .. 16#10FFFF#
       and then Character'Pos (T (T'First + O)) = 240 + V / 262144
       and then Character'Pos (T (T'First + O + 1)) = 128 + (V / 4096) mod 64
       and then Character'Pos (T (T'First + O + 2)) = 128 + (V / 64) mod 64
       and then Character'Pos (T (T'First + O + 3)) = 128 + V mod 64);

   procedure Pair (S : Wide_String; I : Natural; T : String; O, V : Natural)
   with
     Pre  =>
       S'Length - I >= 2
       and then High (S (S'First + I))
       and then Low (S (S'First + I + 1))
       and then V = Supplementary (S, I)
       and then Four (T, O, V)
       and then Decoded (T, S, O, I),
     Post => Decoded (T, S, O + 4, I + 2);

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
      N     : Positive)
   with
     Pre  =>
       S'Length - I >= 8
       and then T'Length - O >= N
       and then N <= 16
       and then Packed (X, F, Pairs, P, Data, N)
       and then (for all J in Words'Range => Unit_At (S, I + J) = Code (X, J))
       and then Decoded (T, S, O, I + F)
       and then T (T'First + O .. T'First + O + (N - 1)) = Data (1 .. N),
     Post => Decoded (T, S, O + N, I + F + Group_Length (Pairs));

   procedure Plain_Run (S : Wide_String; T : String; I : Natural; N : Positive)
   with
     Pre  =>
       N <= S'Length - I
       and then N <= T'Length - I
       and then Decoded (T, S, I, I)
       and then (for all J in 1 .. N =>
                   Wide_Character'Pos (S (S'First + I + (J - 1))) < 128)
       and then (for all J in 1 .. N =>
                   Character'Pos (T (T'First + I + (J - 1)))
                   = Wide_Character'Pos (S (S'First + I + (J - 1)))),
     Post => Decoded (T, S, I + N, I + N);
end UTF16_Transfer;
