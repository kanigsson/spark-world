--  One left-to-right step on a caller-owned argument list.

package Command_Options
  with Pure, SPARK_Mode, Always_Terminates
is
   Text_Capacity : constant := 256;
   type Text is record
      Data   : String (1 .. Text_Capacity) := [others => ' '];
      Length : Natural range 0 .. Text_Capacity := 0;
   end record;
   function T (Value : String) return Text
   with
     Pre  => Value'Length <= Text_Capacity,
     Post =>
       T'Result.Length = Value'Length
       and then T'Result.Data (1 .. Value'Length) = Value;
   function Image (Value : Text) return String
   is (Value.Data (1 .. Value.Length));
   type Option_Descriptor is record
      Long_Name    : Text;
      Short_Name   : Character := Character'Val (0);
      Summary      : Text;
      Default      : Boolean := False;
      Changes_Type : Boolean := False;
      Value_Name   : Text;
   end record;
   type Text_Array is array (Positive range <>) of Text;
   type Option_Array is array (Positive range <>) of Option_Descriptor;

   function Matches
     (Spec : Option_Descriptor; Argument : String) return Boolean
   is (Argument = "--" & Image (Spec.Long_Name)
       or else (Spec.Short_Name /= ASCII.NUL
                and then Argument = "-" & Spec.Short_Name));

   function Find (Options : Option_Array; Argument : String) return Natural
   with
     Post =>
       (Find'Result = 0
        or else (Find'Result in Options'Range
                 and then Matches (Options (Find'Result), Argument)))
       and then (for all I in Options'Range =>
                   (if Find'Result = 0 or else I < Find'Result
                    then not Matches (Options (I), Argument)));

   type Unknown_Short_Policy is (Reject, As_Operand);
   type Item_Kind is (Operand, Separator, Switch, Unknown, Missing_Value);
   type Cursor is record
      Consumed, Operands : Natural := 0;
      End_Options        : Boolean := False;
   end record;
   type Decision is record
      Kind  : Item_Kind;
      Index : Natural;
      After : Cursor;
   end record;

   --  Argument is token Before.Consumed + 1 of Total. A switch with a
   --  Value_Name consumes the following token literally, even "--".
   --  An operand's original position is After.Consumed and its ordinal
   --  among operands is After.Operands. Index is the descriptor or zero.
   function Step
     (Options       : Option_Array;
      Argument      : String;
      Before        : Cursor;
      Total         : Positive;
      Unknown_Short : Unknown_Short_Policy := Reject) return Decision
   with
     Pre  =>
       Before.Operands <= Before.Consumed and then Before.Consumed < Total,
     Post =>
       (declare
          D              : constant Decision := Step'Result;
          Candidate      : constant Boolean :=
            not Before.End_Options
            and then Argument'Length > 1
            and then Argument (Argument'First) = '-'
            and then Argument /= "--";
          Match          : constant Natural :=
            (if Candidate then Find (Options, Argument) else 0);
          Value_Expected : constant Boolean :=
            Match /= 0 and then Options (Match).Value_Name.Length > 0;
        begin
          D.Index = Match
          and then D.Kind
                   = (if not Before.End_Options and then Argument = "--"
                      then Separator
                      elsif Match /= 0
                      then
                        (if Value_Expected and then Before.Consumed + 1 = Total
                         then Missing_Value
                         else Switch)
                      elsif Candidate
                        and then (Unknown_Short = Reject
                                  or else Argument (Argument'First + 1) = '-')
                      then Unknown
                      else Operand)
          and then D.After.End_Options
                   = (Before.End_Options or D.Kind = Separator)
          and then D.After.Consumed in Before.Consumed + 1 .. Total
          and then D.After.Consumed - Before.Consumed
                   = (if D.Kind = Switch and Value_Expected then 2 else 1)
          and then D.After.Operands
                   = Before.Operands + Boolean'Pos (D.Kind = Operand)
          and then D.After.Operands <= D.After.Consumed);
end Command_Options;
