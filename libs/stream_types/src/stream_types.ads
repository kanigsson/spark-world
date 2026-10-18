with Ion;

package Stream_Types
  with SPARK_Mode
is
   Max_Types       : constant := 512;
   Max_Fields      : constant := 2_048;
   Max_Presences   : constant := 512;
   Max_Constraints : constant := 4_096;
   Max_Work        : constant := 4_096;
   Label_Capacity  : constant := 128;
   type Label is record
      Data   : String (1 .. Label_Capacity) := [others => ' '];
      Length : Natural range 0 .. Label_Capacity := 0;
   end record;
   function L (Value : String) return Label
   with Pre => Value'Length <= Label_Capacity;
   function Image (Value : Label) return String
   is (Ion.Slice (Value.Data, 0, Value.Length));
   subtype Type_ID is Natural range 0 .. Max_Types;
   subtype Field_ID is Natural range 0 .. Max_Fields;
   subtype Presence_ID is Positive range 1 .. Max_Presences;
   Required        : constant Presence_ID := 1;
   Optional        : constant Presence_ID := 2;
   Absent          : constant Presence_ID := 3;
   type Type_Kind is
     (Any_Type,
      Null_Type,
      Bool_Type,
      Int_Type,
      Float_Type,
      Decimal_Type,
      Timestamp_Type,
      Symbol_Type,
      String_Type,
      Clob_Type,
      Blob_Type,
      Sexp_Type,
      Variable_Type,
      Row_Variable,
      Record_Type,
      List_Type,
      Nullable_Type,
      Named_Type);
   type Type_Set is array (Type_Kind) of Boolean;
   type Type_Node is record
      Kind              : Type_Kind := Any_Type;
      Link, Child, Tail : Type_ID := 0;
      First             : Field_ID := 0;
      Name              : Label;
      Allowed           : Type_Set := [others => True];
   end record;
   type Field_Node is record
      Name     : Label;
      Value    : Type_ID := 0;
      Presence : Presence_ID := Required;
      Next     : Field_ID := 0;
   end record;
   type Presence_Kind is
     (Required_Field, Optional_Field, Absent_Field, Presence_Variable);
   type Presence_Node is record
      Kind : Presence_Kind := Presence_Variable;
      Link : Natural range 0 .. Max_Presences := 0;
   end record;
   type Lacks_Constraint is record
      Row  : Type_ID := 0;
      Name : Label;
   end record;
   type Type_Array is array (1 .. Max_Types) of Type_Node;
   type Field_Array is array (1 .. Max_Fields) of Field_Node;
   type Presence_Array is array (Presence_ID) of Presence_Node;
   type Constraint_Array is array (1 .. Max_Constraints) of Lacks_Constraint;
   type Arena is record
      Count            : Type_ID := 1;
      Field_Count      : Field_ID := 0;
      Presence_Count   : Presence_ID := 3;
      Constraint_Count : Natural range 0 .. Max_Constraints := 0;
      Nodes            : Type_Array :=
        [1 => (Kind => Record_Type, others => <>), others => <>];
      Fields           : Field_Array := [others => <>];
      Presences        : Presence_Array :=
        [1      => (Required_Field, 0),
         2      => (Optional_Field, 0),
         3      => (Absent_Field, 0),
         others => <>];
      Constraints      : Constraint_Array := [others => <>];
      Error            : Label;
   end record;
   Empty_Row       : constant Type_ID := 1;
   type Scheme is record
      Input, Output : Type_ID := 0;
      --  Zero input means unused stdin; zero output means plain text.
   end record;
   procedure Fail
     (A : in out Arena; Message : String; Status : in out Ion.Status_Type)
   with
     Global => null,
     Always_Terminates,
     Post   => A.Field_Count = A.Field_Count'Old and A.Count = A.Count'Old;
   procedure New_Type
     (A           : in out Arena;
      Kind        : Type_Kind;
      ID          : out Type_ID;
      Status      : in out Ion.Status_Type;
      Child, Tail : Type_ID := 0;
      Name        : String := "")
   with Global => null, Always_Terminates;
   procedure New_Presence
     (A : in out Arena; ID : out Presence_ID; Status : in out Ion.Status_Type)
   with Global => null, Always_Terminates;
   function Resolve (A : Arena; ID : Type_ID) return Type_ID
   with Global => null;
   function Base (A : Arena; ID : Type_ID) return Type_ID
   with Global => null;
   function Presence (A : Arena; ID : Presence_ID) return Presence_ID
   with Global => null;
   procedure Add_Field
     (A         : in out Arena;
      Record_ID : Type_ID;
      Name      : String;
      Value     : Type_ID;
      Status    : in out Ion.Status_Type;
      Presence  : Presence_ID := Required)
   with Global => null, Always_Terminates;
   procedure Lacks
     (A      : in out Arena;
      Row    : Type_ID;
      Name   : Label;
      Status : in out Ion.Status_Type)
   with
     Global => null,
     Always_Terminates,
     Post   => A.Field_Count = A.Field_Count'Old and A.Count = A.Count'Old;
   function Find_Field
     (A : Arena; Record_ID : Type_ID; Name : String) return Field_ID
   with Global => null;
   procedure Constrain
     (A       : in out Arena;
      Value   : Type_ID;
      Allowed : Type_Set;
      Status  : in out Ion.Status_Type)
   with Global => null, Always_Terminates;
   --  On failure the arena retains valid, possibly partial substitutions.
   --  Callers discard a failed inference rather than trying to reuse it.
   procedure Unify
     (A           : in out Arena;
      Left, Right : Type_ID;
      Status      : in out Ion.Status_Type;
      Directional : Boolean := False)
   with Global => null, Always_Terminates;
   --  Directional=True means Left is a consumer and Right a producer.
end Stream_Types;
