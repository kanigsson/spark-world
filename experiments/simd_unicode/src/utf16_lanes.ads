with Interfaces; use Interfaces;
with Vectors;    use Vectors;
with Layouts;    use Layouts;

package UTF16_Lanes
  with SPARK_Mode, Always_Terminates
is
   subtype Unit_Value is Natural range 0 .. 65535;
   function Code (X : Words; I : Natural) return Unit_Value
   is (Natural (X (I)))
   with Ghost, Pre => I < 8;
   function BMP (V : Unit_Value) return Boolean
   is (V not in 16#D800# .. 16#DFFF#)
   with Ghost;
   function Width (V : Unit_Value) return Span
   is (if V < 128 then 1 elsif V < 2048 then 2 else 3)
   with Ghost;
   --  Byte J counted backwards from the end of a BMP encoding.
   function Digit (V : Unit_Value; J : Natural) return Natural
   is (case J is
         when 0      => (if V < 128 then V else 128 + V mod 64),
         when 1      =>
           (if V < 2048 then 192 + V / 64 else 128 + (V / 64) mod 64),
         when others => 224 + V / 4096)
   with Ghost;
   --  The byte view goes through a native SIMD type. Without this
   --  identity GCC 16 spills the surrogate comparison, lead bytes and
   --  interleaved words, then rebuilds each register from two halves.
   function In_Register (X : Words) return Words
   is (W (B (X)))
   with Inline_Always, Post => In_Register'Result = X;

   function Flags (X : Words; Threshold : Unsigned_16) return Words
   with
     Inline_Always,
     Post =>
       (for all I in Words'Range =>
          Flags'Result (I) = (if X (I) > Threshold then 65535 else 0));
   function Empty (X : Words) return Boolean
   with
     Inline_Always,
     Post => Empty'Result = (for all I in Words'Range => X (I) = 0);
   function Ordinary (X : Words) return Boolean
   with
     Inline_Always,
     Post => Ordinary'Result = (for all I in Words'Range => BMP (Code (X, I)));

   function Classes (X, M, H : Words) return Boolean
   is (for all I in Words'Range =>
         M (I) = (if X (I) > 127 then 65535 else 0)
         and H (I) = (if X (I) > 2047 then 65535 else 0))
   with Ghost;
   function Reversed
     (X : Words; Y : Bytes; F : Natural; Pairs : Boolean) return Boolean
   is ((if Pairs then F = 0 else F in 0 | 4)
       and then (for all I in 0 .. Group_Length (Pairs) - 1 =>
                   (declare
                      V : constant Unit_Value := Code (X, F + I);
                      A : constant Natural := Spacing (Pairs) * I;
                    begin
                      Natural (Y (A)) = Digit (V, 0)
                      and then (if V >= 128
                                then Natural (Y (A + 1)) = Digit (V, 1))
                      and then (if V >= 2048
                                then
                                  not Pairs
                                  and then Natural (Y (A + 2))
                                           = Digit (V, 2)))))
   with Ghost;
   function Last_Two (X, M, H : Words) return Bytes
   with
     Inline_Always,
     Pre  => Classes (X, M, H),
     Post =>
       (for all I in Words'Range =>
          Natural (Last_Two'Result (2 * I)) = Digit (Code (X, I), 0)
          and Natural (Last_Two'Result (2 * I + 1)) = Digit (Code (X, I), 1));

   function Leads (X : Words) return Words
   with
     Inline_Always,
     Post =>
       (for all I in Words'Range =>
          Natural (Leads'Result (I)) = Digit (Code (X, I), 2));

   function Matches
     (X : Words; K : Pack_Key; F : Natural; Pairs : Boolean) return Boolean
   is ((if Pairs then F = 0 else F in 0 | 4)
       and then (for all I in 0 .. Group_Length (Pairs) - 1 =>
                   Pack_Width (K, Pairs, I) = Width (Code (X, F + I))))
   with Ghost;

   function Short_Key (X, M : Words) return Pack_Key
   with
     Inline_Always,
     Pre  =>
       (for all I in Words'Range =>
          X (I) < 2048 and M (I) = (if X (I) > 127 then 65535 else 0)),
     Post => Matches (X, Short_Key'Result, 0, True);
   procedure Long_Keys (X, M, H : Words; K1, K2 : out Pack_Key)
   with
     Inline_Always,
     Pre  => Classes (X, M, H),
     Post => Matches (X, K1, 0, False) and Matches (X, K2, 4, False);
end UTF16_Lanes;
