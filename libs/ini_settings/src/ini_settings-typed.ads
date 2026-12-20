with Command_Choices;
with Fast_Strings.Paths;
with Ore.Integers;

package Ini_Settings.Typed
  with Pure, SPARK_Mode, Always_Terminates
is
   type Read_Status is
     (Unset,
      Syntax_Error,
      Invalid_Value,
      Out_Of_Range,
      As_Boolean,
      As_Integer,
      As_Choice,
      As_Path);
   subtype Failure is Read_Status range Syntax_Error .. Out_Of_Range;
   subtype Value_Kind is Read_Status range As_Boolean .. As_Path;
   type Reading (Status : Read_Status := Unset) is record
      case Status is
         when Unset =>
            null;

         when Failure =>
            Error_Offset : Natural;

         when As_Boolean =>
            Flag : Boolean;

         when As_Integer =>
            Number : Ore.Integers.Number;

         when As_Choice =>
            Choice : Command_Choices.Choice;

         when As_Path =>
            Path : Span;
      end case;
   end record;

   function Numeric (Source : String; Field : Span) return Reading
   is (declare
         N : constant Ore.Integers.Read_Result :=
           Ore.Integers.Read (Text (Source, Field));
       begin
         (case N.Status is
            when Ore.Integers.Ok                             =>
              (As_Integer, N.Value),
            when Ore.Integers.Empty | Ore.Integers.Non_Digit =>
              (Invalid_Value, Field.Offset + N.Error_Offset),
            when Ore.Integers.Too_Large                      =>
              (Out_Of_Range, Field.Offset + N.Error_Offset)))
   with
     Pre  => Inside (Source, Field),
     Post =>
       (Static =>
          Numeric'Result.Status in As_Integer | Invalid_Value | Out_Of_Range
          and then (if Numeric'Result.Status in Failure
                    then
                      Numeric'Result.Error_Offset
                      in Field.Offset .. Field.Offset + Field.Length));

   function Convert
     (Source : String; Field : Span; Kind : Value_Kind) return Reading
   is (declare
         S : constant String := Text (Source, Field);
       begin
         (case Kind is
            when As_Boolean =>
              (if S = "true"
               then (As_Boolean, True)
               elsif S = "false"
               then (As_Boolean, False)
               else (Invalid_Value, Field.Offset)),
            when As_Integer => Numeric (Source, Field),
            when As_Choice  =>
              (if Command_Choices.Valid (S)
               then (As_Choice, Command_Choices.Value (S))
               else (Invalid_Value, Field.Offset)),
            when As_Path    =>
              (if S'Length = 0 or else Find (S, ASCII.NUL) /= 0
               then (Invalid_Value, Field.Offset)
               else (As_Path, Field))))
   with
     Pre  => Inside (Source, Field),
     Post =>
       (Static =>
          Convert'Result.Status in Kind | Invalid_Value | Out_Of_Range
          and then (if Convert'Result.Status in Failure
                    then Convert'Result.Error_Offset <= Source'Length)
          and then (if Convert'Result.Status = As_Path
                    then Convert'Result.Path = Field));

   function Read
     (Source, Section, Key : String; Kind : Value_Kind) return Reading
   is (declare
         R : constant Lookup_Result := Lookup (Source, Section, Key);
       begin
         (case R.Status is
            when Missing   => (Status => Unset),
            when Malformed => (Syntax_Error, R.Error_Offset),
            when Found     => Convert (Source, R.Value, Kind)))
   with
     Post =>
       (Static =>
          Read'Result.Status in Unset | Failure | Kind
          and then (if Read'Result.Status in Failure
                    then Read'Result.Error_Offset <= Source'Length)
          and then (if Read'Result.Status = As_Path
                    then Inside (Source, Read'Result.Path)));

   --  Only absence selects a default. The caller must handle errors first.
   function Value_Or (Item : Reading; Default : Boolean) return Boolean
   is (if Item.Status = Unset then Default else Item.Flag)
   with Pre => Item.Status in Unset | As_Boolean;

   function Value_Or
     (Item : Reading; Default : Ore.Integers.Number) return Ore.Integers.Number
   is (if Item.Status = Unset then Default else Item.Number)
   with Pre => Item.Status in Unset | As_Integer;

   function Value_Or
     (Item : Reading; Default : Command_Choices.Choice)
      return Command_Choices.Choice
   is (if Item.Status = Unset then Default else Item.Choice)
   with Pre => Item.Status in Unset | As_Choice;

   --  Preserve the raw path by default. Normalization is an explicit
   --  lexical operation on either the configured spelling or the default.
   function Path_Or
     (Source    : String;
      Item      : Reading;
      Default   : String;
      Normalize : Boolean := False) return String
   is (declare
         P : constant String :=
           (if Item.Status = Unset then Default else Text (Source, Item.Path));
       begin
         (if Normalize then Fast_Strings.Paths.Normalize (P) else P))
   with
     Pre =>
       Item.Status = Unset
       or else (Item.Status = As_Path and then Inside (Source, Item.Path));
end Ini_Settings.Typed;
