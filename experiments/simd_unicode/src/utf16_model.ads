with UTF8_Model; use UTF8_Model;

--  The strings are related by a sequence of complete Unicode scalars.
--  Counts are relative to the first element of each slice.

package UTF16_Model
  with SPARK_Mode, Ghost, Always_Terminates
is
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
     Pre  => I <= S'Length and O <= T'Length,
     Post => (if I = 0 then Decoded'Result = (O = 0));

   --  Eliminate the last scalar of a nonempty decoded prefix. Together
   --  with Append and the empty case this characterizes Decoded.
   procedure Last_Scalar
     (S : String; T : Wide_String; I, O : Natural; W : out Size)
   with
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
     Pre  =>
       S'Length - I >= W
       and then T'Length - O >= Length (W)
       and then Next (S, Position (I)) = W
       and then Encodes (T, O, Value (S, Position (I), W), W)
       and then Decoded (S, T, I, O),
     Post => Decoded (S, T, I + W, O + Length (W));

   procedure Preserve (S : String; A, B : Wide_String; I, O : Natural)
   with
     Pre  =>
       I <= S'Length
       and then O <= A'Length
       and then O <= B'Length
       and then A'First = B'First
       and then A (A'First .. A'First - 1 + O) = B (B'First .. B'First - 1 + O)
       and then Decoded (S, A, I, O),
     Post => Decoded (S, B, I, O);
end UTF16_Model;
