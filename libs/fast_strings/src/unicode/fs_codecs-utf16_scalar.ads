with FS_Codecs.UTF16_Model; use FS_Codecs.UTF16_Model;

package FS_Codecs.UTF16_Scalar
  with SPARK_Mode, Ghost, Always_Terminates
is
   subtype Unit_Value is Natural range 0 .. 65535;
   function BMP (V : Unit_Value) return Boolean
   is (V not in 16#D800# .. 16#DFFF#);
   function Width (V : Unit_Value) return Size
   is (if V < 128 then 1 elsif V < 2048 then 2 else 3);
   --  Byte J counted backwards from the end of a BMP encoding.
   function Digit (V : Unit_Value; J : Natural) return Natural
   is (case J is
         when 0      => (if V < 128 then V else 128 + V mod 64),
         when 1      =>
           (if V < 2048 then 192 + V / 64 else 128 + (V / 64) mod 64),
         when others => 224 + V / 4096);
   function Emitted (T : String; A, L : Natural; V : Unit_Value) return Boolean
   is (L <= T'Length
       and then L - A = Width (V)
       and then BMP (V)
       and then Character'Pos (T (T'First + (L - 1))) = Digit (V, 0)
       and then (if V >= 128
                 then Character'Pos (T (T'First + (L - 2))) = Digit (V, 1))
       and then (if V >= 2048
                 then Character'Pos (T (T'First + A)) = Digit (V, 2)));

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

end FS_Codecs.UTF16_Scalar;
