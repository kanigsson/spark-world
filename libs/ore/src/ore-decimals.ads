--  Strict ASCII decimal input. Prefix accumulation starts at zero.
--  A complete token requires at least one digit, with leading zeroes allowed.

package Ore.Decimals
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Accumulator is Integer range -1 .. Natural'Last;

   --  A failed step stays failed. Limit may be smaller than a single digit.
   function Append_Digit
     (Value : Accumulator; C : Character; Limit : Natural) return Accumulator
   is (if Value < 0 or else C not in '0' .. '9'
       then -1
       else
         (declare
            D : constant Natural := Character'Pos (C) - Character'Pos ('0');
          begin
            (if D > Limit or else Value > (Limit - D) / 10
             then -1
             else 10 * Value + D)))
   with Post => Append_Digit'Result <= Limit;

   function Prefix (Text : String; Limit : Natural) return Accumulator
   is (if Text'Length = 0
       then 0
       else
         Append_Digit
           (Prefix (Text (Text'First .. Text'Last - 1), Limit),
            Text (Text'Last),
            Limit))
   with
     Ghost,
     Subprogram_Variant => (Decreases => Text'Length),
     Post               => Prefix'Result <= Limit;

   type Read_Status is (Ok, Empty, Non_Digit, Too_Large);
   type Read_Result (Status : Read_Status := Empty) is record
      case Status is
         when Ok =>
            Value : Natural;

         when others =>
            Error_Offset : Natural;
      end case;
   end record;

   --  The first rejected byte has zero-based offset Error_Offset.
   function Read
     (Text : String; Limit : Natural := Natural'Last) return Read_Result
   with
     Post =>
       (Static =>
          (declare
             R : constant Read_Result := Read'Result;
           begin
             (case R.Status is
                when Empty  => Text'Length = 0 and then R.Error_Offset = 0,
                when Ok     =>
                  Text'Length > 0 and then R.Value = Prefix (Text, Limit),
                when others =>
                  R.Error_Offset < Text'Length
                  and then (declare
                              I : constant Positive :=
                                Text'First + R.Error_Offset;
                            begin
                              Prefix (Text (Text'First .. I - 1), Limit) >= 0
                              and then Prefix (Text (Text'First .. I), Limit)
                                       = -1
                              and then (R.Status = Too_Large)
                                       = (Text (I) in '0' .. '9')))));
end Ore.Decimals;
