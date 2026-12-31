with FS_Codecs.UTF8_Model; use FS_Codecs.UTF8_Model;

--  The strings are related by a sequence of complete Unicode scalars.
--  Counts are relative to the first element of each slice.

package FS_Codecs.UTF16_Model
  with SPARK_Mode, Always_Terminates
is
   --  At every boundary, including both ends, the previous unit is
   --  a high surrogate exactly when the next one is a low surrogate.
   function High (C : Wide_Character) return Boolean
   is (Wide_Character'Pos (C) in 16#D800# .. 16#DBFF#);
   function Low (C : Wide_Character) return Boolean
   is (Wide_Character'Pos (C) in 16#DC00# .. 16#DFFF#);
   function Paired (T : Wide_String; I : Natural) return Boolean
   is ((I = 0 or else not High (T (T'First + (I - 1))))
       and then (for all J in 0 .. I - 1 =>
                   Low (T (T'First + J))
                   = (J > 0 and then High (T (T'First + (J - 1))))))
   with Pre => I <= T'Length;
   function Valid (T : Wide_String) return Boolean
   is (Paired (T, T'Length));

   subtype Size is Positive range 1 .. 4;
   function Number (A, B, C, D : Octet; W : Size) return Natural
   is (case W is
         when 1 => Natural (A),
         when 2 => (Natural (A) mod 32) * 64 + Natural (B) mod 64,
         when 3 =>
           (Natural (A) mod 16)
           * 4096
           + (Natural (B) mod 64) * 64
           + Natural (C) mod 64,
         when 4 =>
           (Natural (A) mod 8)
           * 262144
           + (Natural (B) mod 64) * 4096
           + (Natural (C) mod 64) * 64
           + Natural (D) mod 64);

   function Value (S : String; I : Offset; W : Size) return Natural
   is (Number (Raw (S, I), Raw (S, I + 1), Raw (S, I + 2), Raw (S, I + 3), W));

   function Length (W : Size) return Positive
   is (if W = 4 then 2 else 1);
   function Encodes
     (T : Wide_String; O : Natural; V : Natural; W : Size) return Boolean
   is (if W = 4
       then
         V in 65536 .. 16#10FFFF#
         and then Wide_Character'Pos (T (T'First + O))
                  = 16#D800# + (V - 65536) / 1024
         and then Wide_Character'Pos (T (T'First + O + 1))
                  = 16#DC00# + V mod 1024
       else
         V not in 16#D800# .. 16#DFFF#
         and Wide_Character'Pos (T (T'First + O)) = V)
   with Pre => T'Length - O >= Length (W);

   function Decoded
     (S : String; T : Wide_String; I, O : Natural) return Boolean
   with
     Ghost,
     Pre  => I <= S'Length and O <= T'Length,
     Post => (if I = 0 then Decoded'Result = (O = 0));

   --  Eliminate the last scalar of a nonempty decoded prefix. Together
   --  with Append and the empty case this characterizes Decoded.
   procedure Last_Scalar
     (S : String; T : Wide_String; I, O : Natural; W : out Size)
   with
     Ghost,
     Pre  =>
       I in 1 .. S'Length and then O <= T'Length and then Decoded (S, T, I, O),
     Post =>
       W <= I
       and then Length (W) <= O
       and then Next (S, Position (I - W)) = W
       and then Encodes (T, O - Length (W), Value (S, Position (I - W), W), W)
       and then Decoded (S, T, I - W, O - Length (W));

   procedure Append (S : String; T : Wide_String; I, O : Natural; W : Size)
   with
     Ghost,
     Pre  =>
       S'Length - I >= W
       and then T'Length - O >= Length (W)
       and then Next (S, Position (I)) = W
       and then Encodes (T, O, Value (S, Position (I), W), W)
       and then Decoded (S, T, I, O),
     Post => Decoded (S, T, I + W, O + Length (W));

   procedure Preserve (S : String; A, B : Wide_String; I, O : Natural)
   with
     Ghost,
     Pre  =>
       I <= S'Length
       and then O <= A'Length
       and then O <= B'Length
       and then A'First = B'First
       and then A (A'First .. A'First - 1 + O) = B (B'First .. B'First - 1 + O)
       and then Decoded (S, A, I, O),
     Post => Decoded (S, B, I, O);

   --  Overlapping stores preserve the relation when they only change
   --  bytes after the decoded prefix.
   procedure Preserve_Bytes (A, B : String; T : Wide_String; I, O : Natural)
   with
     Ghost,
     Pre  =>
       I <= A'Length
       and then I <= B'Length
       and then O <= T'Length
       and then A'First = B'First
       and then A (A'First .. A'First - 1 + I) = B (B'First .. B'First - 1 + I)
       and then Decoded (A, T, I, O),
     Post => Decoded (B, T, I, O);

   --  Decoded implies that both prefixes end at scalar boundaries.
   procedure Well_Formed (S : String; T : Wide_String; I, O : Natural)
   with
     Ghost,
     Pre                =>
       I <= S'Length and then O <= T'Length and then Decoded (S, T, I, O),
     Post               =>
       Checked (S, Position (I))
       and Boundary (S, Position (I))
       and Paired (T, O),
     Subprogram_Variant => (Decreases => I);

   procedure Complete (S : String; T : Wide_String; I, O : Natural)
   with
     Ghost,
     Pre  =>
       I <= S'Length and then O <= T'Length and then Decoded (S, T, I, O),
     Post =>
       Paired (T, O)
       and then UTF8_Model.Valid (S (S'First .. S'First - 1 + I))
       and then Decoded (S (S'First .. S'First - 1 + I), T, I, O);
end FS_Codecs.UTF16_Model;
