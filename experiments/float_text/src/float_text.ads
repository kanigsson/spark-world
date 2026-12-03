with Interfaces;

package Float_Text
  with SPARK_Mode, Pure, Always_Terminates
is
   type Precision is (Binary32, Binary64);
   subtype Bits is Interfaces.Unsigned_64;
   use type Bits;

   function Sign_Bit (P : Precision) return Bits
   is (if P = Binary32 then 2**31 else 2**63);

   --  The magnitude of positive infinity, immediately after the last finite.
   function Infinity (P : Precision) return Bits
   is (if P = Binary32 then 16#7F80_0000# else 16#7FF0_0000_0000_0000#);

   function Is_Finite (P : Precision; Raw : Bits) return Boolean
   is (Raw < Infinity (P)
       or else (Raw >= Sign_Bit (P)
                and then Raw - Sign_Bit (P) < Infinity (P)));

   type Parse_Status is (Ok, Invalid, Overflow);
   type Parse_Result (Status : Parse_Status := Invalid) is record
      case Status is
         when Ok =>
            Raw : Bits;

         when others =>
            null;
      end case;
   end record;
end Float_Text;
