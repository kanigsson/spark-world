with Ion.Documents;
with Ion.Symbols;
with Ion.Builders;

package Manipulation.Runtime
  with SPARK_Mode
is
   type Storage is
     (Missing_Value,
      Input_Value,
      Accumulator_Value,
      Integer_Value,
      Boolean_Value,
      String_Value,
      Symbol_Value,
      Null_Value,
      Constructed_Value);
   type Value is record
      Location     : Storage := Missing_Value;
      Reference    : Ion.Documents.Node_ID := 0;
      Expression   : Expr_ID := 0;
      Integer_Data : Long_Long_Integer := 0;
      Boolean_Data : Boolean := False;
   end record;
   type Value_Array is array (1 .. Max_Expressions) of Value;
   type Evaluation is record
      Values : Value_Array := [others => <>];
      Root   : Value;
      Keep   : Boolean := True;
      Error  : Stream_Types.Label;
   end record;
   procedure Evaluate
     (P         : Program;
      Data      : String;
      D         : Ion.Documents.Document;
      Table     : Ion.Symbols.Table;
      Acc_Data  : String;
      Acc_D     : Ion.Documents.Document;
      Acc_Table : Ion.Symbols.Table;
      Result    : out Evaluation;
      Status    : out Ion.Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Ion.Documents.Valid (D, Data'Length)
       and then Ion.Symbols.Valid (Table)
       and then Ion.Documents.Valid (Acc_D, Acc_Data'Length)
       and then Ion.Symbols.Valid (Acc_Table);
   procedure Emit
     (P         : Program;
      Result    : Evaluation;
      Data      : String;
      D         : Ion.Documents.Document;
      Table     : Ion.Symbols.Table;
      Acc_Data  : String;
      Acc_D     : Ion.Documents.Document;
      Acc_Table : Ion.Symbols.Table;
      Buffer    : in out String;
      Builder   : in out Ion.Builders.State;
      Status    : in out Ion.Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last
       and then Ion.Documents.Valid (D, Data'Length)
       and then Ion.Symbols.Valid (Table)
       and then Ion.Documents.Valid (Acc_D, Acc_Data'Length)
       and then Ion.Symbols.Valid (Acc_Table)
       and then Ion.Builders.Valid (Builder, Buffer'Length),
     Post   => Ion.Builders.Valid (Builder, Buffer'Length);
end Manipulation.Runtime;
