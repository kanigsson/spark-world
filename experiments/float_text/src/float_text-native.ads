with Float_Text.Codec;

--  Host adapter for IEEE binary32 Float and binary64 Long_Float.

package Float_Text.Native
  with SPARK_Mode, Always_Terminates
is
   --  On these IEEE hosts, valid scalar values have finite encodings.
   --  Decoding a finite encoding preserves every bit, including signed zero.
   function To_Bits (Value : Float) return Bits
   with
     Global => null,
     Post   => (if Value'Valid then Is_Finite (Binary32, To_Bits'Result));

   function To_Float (Raw : Bits) return Float
   with
     Global => null,
     Pre    => Is_Finite (Binary32, Raw),
     Post   => To_Bits (To_Float'Result) = Raw;

   function To_Bits (Value : Long_Float) return Bits
   with
     Global => null,
     Post   => (if Value'Valid then Is_Finite (Binary64, To_Bits'Result));

   function To_Long_Float (Raw : Bits) return Long_Float
   with
     Global => null,
     Pre    => Is_Finite (Binary64, Raw),
     Post   => To_Bits (To_Long_Float'Result) = Raw;

   type Float_Result (Status : Parse_Status := Invalid) is record
      case Status is
         when Ok =>
            Value : Float;

         when Invalid | Overflow =>
            null;
      end case;
   end record;

   function Parse_Float (Text : String) return Float_Result
   with
     Post =>
       (declare
          Model : constant Parse_Result := Codec.Parse (Binary32, Text);
        begin
          Parse_Float'Result.Status = Model.Status
          and then (if Model.Status = Ok
                    then To_Bits (Parse_Float'Result.Value) = Model.Raw));

   function Format (Value : Float) return String
   is (Codec.Format (Binary32, To_Bits (Value)))
   with
     Pre  => Value'Valid,
     Post =>
       (declare
          Parsed : constant Float_Result := Parse_Float (Format'Result);
        begin
          Parsed.Status = Ok
          and then To_Bits (Parsed.Value) = To_Bits (Value));

   type Long_Float_Result (Status : Parse_Status := Invalid) is record
      case Status is
         when Ok =>
            Value : Long_Float;

         when Invalid | Overflow =>
            null;
      end case;
   end record;

   function Parse_Long_Float (Text : String) return Long_Float_Result
   with
     Post =>
       (declare
          Model : constant Parse_Result := Codec.Parse (Binary64, Text);
        begin
          Parse_Long_Float'Result.Status = Model.Status
          and then (if Model.Status = Ok
                    then To_Bits (Parse_Long_Float'Result.Value) = Model.Raw));

   function Format (Value : Long_Float) return String
   is (Codec.Format (Binary64, To_Bits (Value)))
   with
     Pre  => Value'Valid,
     Post =>
       (declare
          Parsed : constant Long_Float_Result :=
            Parse_Long_Float (Format'Result);
        begin
          Parsed.Status = Ok
          and then To_Bits (Parsed.Value) = To_Bits (Value));
end Float_Text.Native;
