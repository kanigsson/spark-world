--  Host adapter for IEEE binary32 Float and binary64 Long_Float.
--  All bit reinterpretation is confined to the ordinary Ada body.

package Float_Text.Native
  with SPARK_Mode
is
   function To_Bits (Value : Float) return Bits;
   function To_Bits (Value : Long_Float) return Bits;
   function To_Float (Raw : Bits) return Float
   with Pre => Is_Finite (Binary32, Raw);
   function To_Long_Float (Raw : Bits) return Long_Float
   with Pre => Is_Finite (Binary64, Raw);
end Float_Text.Native;
