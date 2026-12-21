with Ore.Decimals;

--  IP addresses in network byte order. No host lookups or implicit names.

package Network_Addresses
  with Pure, SPARK_Mode, Always_Terminates
is
   type Family is (IPv4, IPv6);
   subtype Port is Natural range 0 .. 65535;
   subtype Prefix_Length is Natural range 0 .. 128;
   type Address (Kind : Family := IPv4) is record
      case Kind is
         when IPv4 =>
            V4 : String (1 .. 4) := [others => ASCII.NUL];

         when IPv6 =>
            V6 : String (1 .. 16) := [others => ASCII.NUL];
      end case;
   end record;
   function Bytes (IP : Address) return String
   is (case IP.Kind is
         when IPv4 => IP.V4,
         when IPv6 => IP.V6)
   with
     Post =>
       Bytes'Result'First = 1
       and then Bytes'Result'Length = (if IP.Kind = IPv4 then 4 else 16);
   function From_Bytes (Data : String) return Address
   is (if Data'Length = 4 then (IPv4, Data) else (IPv6, Data))
   with Pre => Data'Length in 4 | 16, Post => Bytes (From_Bytes'Result) = Data;
   function Width (IP : Address) return Prefix_Length
   is (if IP.Kind = IPv4 then 32 else 128);
   function Bit (IP : Address; Index : Natural) return Boolean
   is (Character'Pos (Bytes (IP) (Index / 8 + 1))
       / (2**(7 - Index mod 8))
       mod 2
       = 1)
   with Pre => Index < Width (IP);
   function Contains
     (Network : Address; Prefix : Prefix_Length; Candidate : Address)
      return Boolean
   is (Network.Kind = Candidate.Kind
       and then Prefix <= Width (Network)
       and then (for all I in 0 .. Prefix - 1 =>
                   Bit (Network, I) = Bit (Candidate, I)));

   type Parse_Result (Valid : Boolean := False) is record
      case Valid is
         when True =>
            Value : Address;

         when False =>
            null;
      end case;
   end record;
   --  The empty encoding denotes a syntax error.
   function Decode (Text : String) return String
   with Post => Decode'Result'Length in 0 | 4 | 16;
   function Parse (Text : String) return Parse_Result
   is (declare
         Wire : constant String := Decode (Text);
       begin
         (if Wire'Length = 0
          then (Valid => False)
          else (True, From_Bytes (Wire))))
   with
     Post =>
       (Static =>
          Parse'Result.Valid = (Decode (Text)'Length > 0)
          and then (if Parse'Result.Valid
                    then Bytes (Parse'Result.Value) = Decode (Text)));
   function Image (IP : Address) return String
   with
     Post =>
       (if IP.Kind = IPv4
        then Image'Result'Length in 7 .. 15
        else Image'Result'Length = 39);
   function Parse_Port (Text : String) return Ore.Decimals.Read_Result
   is (Ore.Decimals.Read (Text, Port'Last));
end Network_Addresses;
