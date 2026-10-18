with Ion;
with Stream_Types;
with Ion.Builders;

package Command_Protocol
  with SPARK_Mode
is
   use Ion;
   Text_Capacity : constant := 256;
   type Text is record
      Data   : String (1 .. Text_Capacity) := [others => ' '];
      Length : Natural range 0 .. Text_Capacity := 0;
   end record;
   function T (Value : String) return Text
   with Pre => Value'Length <= Text_Capacity;
   function Image (Value : Text) return String
   is (Slice (Value.Data, 0, Value.Length));
   type Option_Descriptor is record
      Long_Name    : Text;
      Short_Name   : Character := Character'Val (0);
      Summary      : Text;
      Default      : Boolean := False;
      Changes_Type : Boolean := False;
      Value_Name   : Text;
   end record;
   type Option_Array is array (Positive range <>) of Option_Descriptor;
   --  Full long or single-letter short spelling, without option bundling.
   function Find (Options : Option_Array; Argument : String) return Natural
   with Post => Find'Result = 0 or else Find'Result in Options'Range;
   type Command_Descriptor is record
      Name, Summary, Usage, Argument_Name, Argument_Summary, Argument_Default :
        Text;
      Multiple_Arguments                                                      :
        Boolean := False;
   end record;
   type Text_Array is array (Positive range <>) of Text;
   procedure Help
     (Info     : Command_Descriptor;
      Options  : Option_Array;
      Examples : Text_Array;
      Buffer   : in out String;
      P        : in out Builders.State;
      Status   : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   --  Start the common signature. The caller adds the ISL schema sequence
   --  under schemas, then closes it with End_Contract.
   procedure Begin_Contract
     (Command       : String;
      Consumes_Ion  : Boolean;
      Input_Is_File : Boolean;
      Produces_Ion  : Boolean;
      Buffer        : in out String;
      P             : in out Builders.State;
      Status        : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   --  Version 2 adds a quantified scheme; concrete ISL remains alongside it.
   procedure Begin_Typed_Contract
     (Command                                   : String;
      Consumes_Ion, Input_Is_File, Produces_Ion : Boolean;
      Types                                     : Stream_Types.Arena;
      Signature                                 : Stream_Types.Scheme;
      Buffer                                    : in out String;
      P                                         : in out Builders.State;
      Status                                    : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   procedure End_Contract
     (Buffer : in out String;
      P      : in out Builders.State;
      Status : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   --  Schema-building primitives. Fields are required unless Optional=True.
   procedure Begin_Type
     (Name, Base : String;
      Buffer     : in out String;
      P          : in out Builders.State;
      Status     : in out Status_Type;
      Annotation : String := "")
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   procedure Begin_Fields
     (Buffer : in out String;
      P      : in out Builders.State;
      Status : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   procedure Field
     (Name, Value_Type : String;
      Buffer           : in out String;
      P                : in out Builders.State;
      Status           : in out Status_Type;
      Optional         : Boolean := False;
      Nonnegative      : Boolean := False)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
   procedure Stream_Type
     (Name, Element : String;
      Buffer        : in out String;
      P             : in out Builders.State;
      Status        : in out Status_Type)
   with
     Global => null,
     Always_Terminates,
     Pre    =>
       Buffer'Last < Positive'Last and then Builders.Valid (P, Buffer'Length),
     Post   => Builders.Valid (P, Buffer'Length);
end Command_Protocol;
