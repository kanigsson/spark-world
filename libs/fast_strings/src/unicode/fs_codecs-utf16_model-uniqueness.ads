--  The common relation determines both prefixes, independently of
--  spare capacity or the lower bounds of the two representations.

package FS_Codecs.UTF16_Model.Uniqueness
  with SPARK_Mode, Ghost, Always_Terminates
is
   procedure Same_Units (S : String; A, B : Wide_String; N, L, R : Natural)
   with
     Global             => null,
     Pre                =>
       N <= S'Length
       and then L <= A'Length
       and then R <= B'Length
       and then Decoded (S, A, N, L)
       and then Decoded (S, B, N, R),
     Post               =>
       L = R
       and then A (A'First .. A'First - 1 + L)
                = B (B'First .. B'First - 1 + R),
     Subprogram_Variant => (Decreases => N);

   procedure Same_Bytes (T : Wide_String; A, B : String; N, L, R : Natural)
   with
     Global             => null,
     Pre                =>
       N <= T'Length
       and then L <= A'Length
       and then R <= B'Length
       and then Decoded (A, T, L, N)
       and then Decoded (B, T, R, N),
     Post               =>
       L = R
       and then A (A'First .. A'First - 1 + L)
                = B (B'First .. B'First - 1 + R),
     Subprogram_Variant => (Decreases => N);
end FS_Codecs.UTF16_Model.Uniqueness;
