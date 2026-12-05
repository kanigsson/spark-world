with Ada.Unchecked_Conversion;

package body Float_Text.Native
  with SPARK_Mode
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

   function To_Bits (Value : Float) return Bits with SPARK_Mode => Off is
      function Encode is new
        Ada.Unchecked_Conversion (Float, Interfaces.Unsigned_32);
   begin
      return Bits (Encode (Value));
   end To_Bits;

   function To_Float (Raw : Bits) return Float with SPARK_Mode => Off is
      function Decode is new
        Ada.Unchecked_Conversion (Interfaces.Unsigned_32, Float);
   begin
      return Decode (Interfaces.Unsigned_32 (Raw));
   end To_Float;

   function Parse_Float (Text : String) return Float_Result is
      Parsed : constant Parse_Result := Codec.Parse (Binary32, Text);
   begin
      case Parsed.Status is
         when Ok       =>
            return (Ok, To_Float (Parsed.Raw));

         when Invalid  =>
            return (Status => Invalid);

         when Overflow =>
            return (Status => Overflow);
      end case;
   end Parse_Float;

   function To_Bits (Value : Long_Float) return Bits with SPARK_Mode => Off is
      function Encode is new Ada.Unchecked_Conversion (Long_Float, Bits);
   begin
      return Encode (Value);
   end To_Bits;

   function To_Long_Float (Raw : Bits) return Long_Float with SPARK_Mode => Off
   is
      function Decode is new Ada.Unchecked_Conversion (Bits, Long_Float);
   begin
      return Decode (Raw);
   end To_Long_Float;

   function Parse_Long_Float (Text : String) return Long_Float_Result is
      Parsed : constant Parse_Result := Codec.Parse (Binary64, Text);
   begin
      case Parsed.Status is
         when Ok       =>
            return (Ok, To_Long_Float (Parsed.Raw));

         when Invalid  =>
            return (Status => Invalid);

         when Overflow =>
            return (Status => Overflow);
      end case;
   end Parse_Long_Float;
end Float_Text.Native;
