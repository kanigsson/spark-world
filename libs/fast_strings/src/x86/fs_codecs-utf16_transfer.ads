with FS_Codecs.UTF16_Scalar; use FS_Codecs.UTF16_Scalar;
with FS_Codecs.Vectors;      use FS_Codecs.Vectors;
with FS_Codecs.Layouts;      use FS_Codecs.Layouts;
with FS_Codecs.UTF16_Lanes;  use FS_Codecs.UTF16_Lanes;
with FS_Codecs.UTF16_Model;  use FS_Codecs.UTF16_Model;
with FS_Codecs.UTF16_Pack;   use FS_Codecs.UTF16_Pack;

package FS_Codecs.UTF16_Transfer
  with SPARK_Mode, Ghost, Always_Terminates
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
end FS_Codecs.UTF16_Transfer;
