with Ada.Unchecked_Conversion;

package body Float_Text.Native
  with SPARK_Mode => Off
is
   pragma
     Compile_Time_Error
       (Float'Size /= 32
          or Float'Machine_Radix /= 2
          or Float'Machine_Mantissa /= 24
          or Float'Machine_Emin /= -125
          or Float'Machine_Emax /= 128
          or not Float'Denorm
          or not Float'Signed_Zeros,
        "IEEE binary32 Float required");
   pragma
     Compile_Time_Error
       (Long_Float'Size /= 64
          or Long_Float'Machine_Radix /= 2
          or Long_Float'Machine_Mantissa /= 53
          or Long_Float'Machine_Emin /= -1021
          or Long_Float'Machine_Emax /= 1024
          or not Long_Float'Denorm
          or not Long_Float'Signed_Zeros,
        "IEEE binary64 Long_Float required");

   function Encode is new
     Ada.Unchecked_Conversion (Float, Interfaces.Unsigned_32);
   function Encode is new Ada.Unchecked_Conversion (Long_Float, Bits);
   function Decode is new
     Ada.Unchecked_Conversion (Interfaces.Unsigned_32, Float);
   function Decode is new Ada.Unchecked_Conversion (Bits, Long_Float);

   function To_Bits (Value : Float) return Bits
   is (Bits (Encode (Value)));
   function To_Bits (Value : Long_Float) return Bits
   is (Encode (Value));
   function To_Float (Raw : Bits) return Float
   is (Decode (Interfaces.Unsigned_32 (Raw)));
   function To_Long_Float (Raw : Bits) return Long_Float
   is (Decode (Raw));
end Float_Text.Native;
