with Stream_Types;
with Ion;

package Manipulation
  with SPARK_Mode
is
   Max_Expressions      : constant := 256;
   Max_Expression_Depth : constant := 32;
   subtype Expr_ID is Natural range 0 .. Max_Expressions;
   type Operation is
     (Require_Operation,
      Where_Operation,
      Project_Operation,
      Map_Operation,
      Fold_Operation);
   type Expr_Kind is
     (Field_Expr,
      Acc_Expr,
      Has_Expr,
      Int_Literal,
      String_Literal,
      Symbol_Literal,
      Bool_Literal,
      Null_Literal,
      Member_Expr,
      Record_Expr,
      List_Expr,
      Not_Expr,
      Negate_Expr,
      Add_Expr,
      Subtract_Expr,
      Multiply_Expr,
      Divide_Expr,
      Modulo_Expr,
      Equal_Expr,
      Not_Equal_Expr,
      Less_Expr,
      Less_Equal_Expr,
      Greater_Expr,
      Greater_Equal_Expr,
      And_Expr,
      Or_Expr);
   type Expr_Node is record
      Kind              : Expr_Kind := Null_Literal;
      Left, Right, Next : Expr_ID := 0;
      Text              : Stream_Types.Label;
      Number            : Long_Long_Integer := 0;
      Bool              : Boolean := False;
      Optional_Access   : Boolean := False;
      Height            : Natural range 0 .. Max_Expression_Depth := 1;
      Value_Type        : Stream_Types.Type_ID := 0;
      Presence          : Stream_Types.Presence_ID := Stream_Types.Required;
   end record;
   type Expr_Array is array (1 .. Max_Expressions) of Expr_Node;
   type Program is record
      Mode        : Operation := Where_Operation;
      Nodes       : Expr_Array := [others => <>];
      Count, Root : Expr_ID := 0;
      Signature   : Stream_Types.Scheme;
      Error       : Stream_Types.Label;
   end record;
   procedure Error
     (P : in out Program; Message : String; Status : in out Ion.Status_Type)
   with Global => null, Always_Terminates;
   procedure Append
     (P      : in out Program;
      N      : Expr_Node;
      ID     : out Expr_ID;
      Status : in out Ion.Status_Type)
   with Global => null, Always_Terminates;
end Manipulation;
