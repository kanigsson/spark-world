with Ore.Characters;

--  Strict signed input. One optional sign followed by one or more digits.
--  Accumulate a nonpositive value so the minimum integer is representable.

package Ore.Integers
  with Pure, SPARK_Mode, Always_Terminates
is
   subtype Radix is Characters.Radix;
   subtype Number is Long_Long_Integer;
   type Read_Status is (Ok, Empty, Non_Digit, Too_Large);
   subtype Failure is Read_Status range Empty .. Too_Large;
   type Read_Result (Status : Read_Status := Empty) is record
      case Status is
         when Ok =>
            Value : Number;

         when others =>
            Error_Offset : Natural;
      end case;
   end record;

   function Has_Sign (Text : String) return Boolean
   is (Text'Length > 0 and then Text (Text'First) in '+' | '-');

   function Is_Negative (Text : String) return Boolean
   is (Text'Length > 0 and then Text (Text'First) = '-');

   --  The model holds the negative magnitude until all digits are read.
   --  A failure at offset K is preserved by every longer prefix.
   function Append
     (Prior    : Read_Result;
      C        : Character;
      Offset   : Natural;
      Negative : Boolean;
      Base     : Radix) return Read_Result
   is (declare
         D     : constant Number := Number (Characters.Value (C, Base));
         Floor : constant Number :=
           (if Negative then Number'First else -Number'Last);
       begin
         (if Prior.Status /= Ok
          then Prior
          elsif D < 0
          then (Non_Digit, Offset)
          elsif Prior.Value < (Floor + D) / Number (Base)
          then (Too_Large, Offset)
          else (Ok, Prior.Value * Number (Base) - D)))
   with
     Pre  => Prior.Status /= Ok or else Prior.Value <= 0,
     Post =>
       (if Append'Result.Status = Ok
        then
          Append'Result.Value
          in (if Negative then Number'First else -Number'Last) .. 0);

   function Prefix
     (Text : String; Negative : Boolean; Base : Radix) return Read_Result
   is (if Text'Length = 0
       then (Ok, 0)
       else
         Append
           (Prefix (Text (Text'First .. Text'Last - 1), Negative, Base),
            Text (Text'Last),
            Text'Length - 1,
            Negative,
            Base))
   with
     Ghost,
     Subprogram_Variant => (Decreases => Text'Length),
     Post               =>
       (if Prefix'Result.Status /= Ok
        then Prefix'Result.Error_Offset < Text'Length
        else
          Prefix'Result.Value
          in (if Negative then Number'First else -Number'Last) .. 0);

   --  Bases use ASCII 0..9 and A..Z or a..z. A sign alone is Empty.
   --  The first offending byte has zero-based offset Error_Offset.
   function Read (Text : String; Base : Radix := 10) return Read_Result
   with
     Post =>
       (Static =>
          (declare
             Skip : constant Natural := Boolean'Pos (Has_Sign (Text));
             Neg  : constant Boolean := Is_Negative (Text);
           begin
             (if Text'Length <= Skip
              then Read'Result = (Empty, Skip)
              else
                (declare
                   R : constant Read_Result :=
                     Prefix (Text (Text'First + Skip .. Text'Last), Neg, Base);
                 begin
                   Read'Result
                   = (if R.Status = Ok
                      then
                        Read_Result'(Ok, (if Neg then R.Value else -R.Value))
                      else
                        Read_Result'
                          (Failure'(R.Status), R.Error_Offset + Skip))))));

   Max_Length : constant := Number'Size + 1;
   function Image (N : Number; Base : Radix := 10) return String
   with
     Post =>
       (Static =>
          (declare
             S : constant String := Image'Result;
           begin
             S'Length in 1 .. Max_Length
             and then S'Last <= Max_Length
             and then S'Length > Boolean'Pos (N < 0)
             and then Is_Negative (S) = (N < 0)
             and then S (S'First) /= '+'
             and then (if N /= 0 then S (S'First + Boolean'Pos (N < 0)) /= '0')
             and then (if N = 0 then S'Length = 1 and then S (S'First) = '0')
             and then (for all I in S'First + Boolean'Pos (N < 0) .. S'Last =>
                         S (I) in '0' .. '9' | 'a' .. 'z')
             and then Read (S, Base) = (Ok, N)));
end Ore.Integers;
