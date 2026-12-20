with Command_Options;
with Ion;
with Stream_Types;
with Ion.Builders;

package Command_Protocol
  with SPARK_Mode
is
   use Ion;
   Text_Capacity : constant := Command_Options.Text_Capacity;
   subtype Text is Command_Options.Text;
   function T (Value : String) return Text renames Command_Options.T;
   function Image (Value : Text) return String renames Command_Options.Image;
   subtype Option_Descriptor is Command_Options.Option_Descriptor;
   subtype Option_Array is Command_Options.Option_Array;
   function Find (Options : Option_Array; Argument : String) return Natural
   renames Command_Options.Find;
   type Command_Descriptor is record
      Name, Summary, Usage, Argument_Name, Argument_Summary, Argument_Default :
        Text;
      Multiple_Arguments                                                      :
        Boolean := False;
   end record;
   subtype Text_Array is Command_Options.Text_Array;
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
