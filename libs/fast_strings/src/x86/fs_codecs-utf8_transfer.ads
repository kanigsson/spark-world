with FS_Codecs.Layouts;     use FS_Codecs.Layouts;
with FS_Codecs.Vectors;     use FS_Codecs.Vectors;
with FS_Codecs.UTF8_Groups; use FS_Codecs.UTF8_Groups;
with FS_Codecs.UTF8_Model;  use FS_Codecs.UTF8_Model;
with FS_Codecs.UTF16_Model; use FS_Codecs.UTF16_Model;

package FS_Codecs.UTF8_Transfer
  with SPARK_Mode, Ghost, Always_Terminates
is
   use type Octet;
   function Ready (S : String; I : Natural) return Boolean
   is (I < S'Length
       and then Boundary (S, Position (I))
       and then Checked
                  (S,
                   Position'Min (Position (S'Length) + 1, Position (I) + 16)));

   function Loaded (S : String; I : Natural; X : Bytes) return Boolean
   is (for all J in Lane => X (J) = Raw (S, Position (I) + Position (J)));

   function Scalar
     (S : String; I : Natural; T : Wide_String; O, A, B, C, D : Natural)
      return Boolean
   is (B <= S'Length - I
       and then B - A in Size
       and then D <= T'Length - O
       and then D - C = Length (B - A)
       and then Next (S, Position (I + A)) = B - A
       and then Encodes (T, O + C, Value (S, Position (I + A), B - A), B - A));

   function Run
     (S : String; I : Natural; T : Wide_String; P, Q : Stops; N : Positive)
      return Boolean
   is (N <= 8
       and then P (0) = 0
       and then Q (0) = 0
       and then (for all J in 1 .. N =>
                   Scalar (S, I, T, 0, P (J - 1), P (J), Q (J - 1), Q (J))));

   --  P and Q are input and output boundaries, including padding.
   --  Real is the number of complete scalars before that padding.
   procedure Trim
     (S    : String;
      I    : Natural;
      X    : Bytes;
      T    : Units;
      P, Q : Stops;
      N    : Group_Size;
      Real : out Positive)
   with
     Pre  =>
       Ready (S, I)
       and then Loaded (S, I, X)
       and then Partitioned (X, P, N)
       and then Output (X, T, P, Q, N),
     Post =>
       Real <= N
       and then Run (S, I, T, P, Q, Real)
       and then Boundary (S, Position (I) + Position (P (Real)))
       and then P (Real) = Natural'Min (S'Length - I, P (N))
       and then Q (Real) in 1 .. P (Real)
       and then Q (Real) <= 8
       and then Q (N) - Q (Real) = P (N) - P (Real);

   --  After the store, append exactly those scalars to the prefix.
   procedure Advance
     (S    : String;
      I    : Natural;
      T    : Wide_String;
      O    : Natural;
      Data : Units;
      P, Q : Stops;
      N    : Positive)
   with
     Pre  =>
       I <= S'Length
       and then O <= T'Length
       and then Decoded (S, T, I, O)
       and then Run (S, I, Data, P, Q, N)
       and then Q (N) in 1 .. 8
       and then T'Length - O >= Q (N)
       and then T (T'First + O .. T'First + O + (Q (N) - 1))
                = Data (1 .. Q (N)),
     Post =>
       P (N) <= S'Length - I and then Decoded (S, T, I + P (N), O + Q (N));
end FS_Codecs.UTF8_Transfer;
