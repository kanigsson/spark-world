with Stream_Types.Wire;

package body Command_Protocol
  with SPARK_Mode
is
   use Ion.Builders;
   function T (Value : String) return Text is
      Result : Text;
   begin
      Result.Data (1 .. Value'Length) := Value;
      Result.Length := Value'Length;
      return Result;
   end T;
   function Find (Options : Option_Array; Argument : String) return Natural is
   begin
      for J in Options'Range loop
         if Argument = "--" & Image (Options (J).Long_Name)
           or else (Options (J).Short_Name /= Character'Val (0)
                    and then Argument = "-" & Options (J).Short_Name)
         then
            return J;
         end if;
      end loop;
      return 0;
   end Find;

   procedure Help
     (Info     : Command_Descriptor;
      Options  : Option_Array;
      Examples : Text_Array;
      Buffer   : in out String;
      P        : in out State;
      Status   : in out Status_Type) is
   begin
      Open (Buffer, P, Struct_Kind, Status, Annotation_1 => "command_help_v1");
      String_Value (Buffer, P, Image (Info.Name), Status, "command");
      String_Value (Buffer, P, Image (Info.Summary), Status, "summary");
      String_Value (Buffer, P, Image (Info.Usage), Status, "usage");
      Open (Buffer, P, List_Kind, Status, "arguments");
      Open (Buffer, P, Struct_Kind, Status);
      String_Value (Buffer, P, Image (Info.Argument_Name), Status, "name");
      String_Value
        (Buffer, P, Image (Info.Argument_Summary), Status, "summary");
      String_Value
        (Buffer, P, Image (Info.Argument_Default), Status, "default");
      Boolean_Value (Buffer, P, Info.Multiple_Arguments, Status, "multiple");
      Close (Buffer, P, Status);
      Close (Buffer, P, Status);
      Open (Buffer, P, List_Kind, Status, "options");
      for Item of Options loop
         pragma Loop_Invariant (Valid (P, Buffer'Length));
         Open (Buffer, P, Struct_Kind, Status);
         String_Value
           (Buffer, P, "--" & Image (Item.Long_Name), Status, "long");
         if Item.Short_Name /= Character'Val (0) then
            String_Value (Buffer, P, "-" & Item.Short_Name, Status, "short");
         end if;
         String_Value (Buffer, P, Image (Item.Summary), Status, "summary");
         if Item.Value_Name.Length /= 0 then
            String_Value
              (Buffer, P, Image (Item.Value_Name), Status, "value_name");
         end if;
         Boolean_Value (Buffer, P, Item.Default, Status, "default");
         Boolean_Value (Buffer, P, Item.Changes_Type, Status, "changes_type");
         Close (Buffer, P, Status);
      end loop;
      Close (Buffer, P, Status);
      Open (Buffer, P, List_Kind, Status, "examples");
      for Item of Examples loop
         pragma Loop_Invariant (Valid (P, Buffer'Length));
         String_Value (Buffer, P, Image (Item), Status);
      end loop;
      Close (Buffer, P, Status);
      Close (Buffer, P, Status);
   end Help;

   procedure Begin_Envelope
     (Command       : String;
      Consumes_Ion  : Boolean;
      Input_Is_File : Boolean;
      Produces_Ion  : Boolean;
      Buffer        : in out String;
      P             : in out State;
      Status        : in out Status_Type;
      Version       : Positive)
   with
     Pre  =>
       Buffer'Last < Positive'Last
       and then Ion.Builders.Valid (P, Buffer'Length),
     Post => Ion.Builders.Valid (P, Buffer'Length)
   is
   begin
      Open
        (Buffer,
         P,
         Struct_Kind,
         Status,
         Annotation_1 =>
           (if Version = 1 then "command_type_v1" else "command_type_v2"));
      Unsigned_Value (Buffer, P, Word (Version), Status, "protocol_version");
      String_Value (Buffer, P, Command, Status, "command");
      Open (Buffer, P, Struct_Kind, Status, "stdin");
      Symbol_Value
        (Buffer,
         P,
         (if Consumes_Ion and not Input_Is_File then "stream" else "unused"),
         Status,
         "mode");
      if Consumes_Ion and not Input_Is_File then
         Symbol_Value (Buffer, P, "ion_binary_1_0", Status, "encoding");
         Symbol_Value
           (Buffer,
            P,
            "input",
            Status,
            (if Version = 1 then "type" else "scheme"));
      end if;
      Close (Buffer, P, Status);
      if Consumes_Ion and Input_Is_File then
         Open (Buffer, P, Struct_Kind, Status, "file_input");
         Symbol_Value (Buffer, P, "ion_binary_1_0", Status, "encoding");
         Symbol_Value (Buffer, P, "input", Status, "type");
         Close (Buffer, P, Status);
      end if;
      Open (Buffer, P, Struct_Kind, Status, "stdout");
      Symbol_Value
        (Buffer,
         P,
         (if Produces_Ion then "ion_binary_1_0" else "text_utf8"),
         Status,
         "encoding");
      if Produces_Ion then
         Symbol_Value
           (Buffer,
            P,
            "output",
            Status,
            (if Version = 1 then "type" else "scheme"));
      end if;
      Close (Buffer, P, Status);
   end Begin_Envelope;
   procedure Begin_Contract
     (Command                                   : String;
      Consumes_Ion, Input_Is_File, Produces_Ion : Boolean;
      Buffer                                    : in out String;
      P                                         : in out State;
      Status                                    : in out Status_Type) is
   begin
      Begin_Envelope
        (Command,
         Consumes_Ion,
         Input_Is_File,
         Produces_Ion,
         Buffer,
         P,
         Status,
         1);
      Open (Buffer, P, List_Kind, Status, "schemas");
      Symbol_Value (Buffer, P, "$ion_schema_2_0", Status);
   end Begin_Contract;
   procedure Begin_Typed_Contract
     (Command                                   : String;
      Consumes_Ion, Input_Is_File, Produces_Ion : Boolean;
      Types                                     : Stream_Types.Arena;
      Signature                                 : Stream_Types.Scheme;
      Buffer                                    : in out String;
      P                                         : in out State;
      Status                                    : in out Status_Type) is
   begin
      Begin_Envelope
        (Command,
         Consumes_Ion,
         Input_Is_File,
         Produces_Ion,
         Buffer,
         P,
         Status,
         2);
      Stream_Types.Wire.Encode (Types, Signature, Buffer, P, Status);
      Open (Buffer, P, List_Kind, Status, "schemas");
      Symbol_Value (Buffer, P, "$ion_schema_2_0", Status);
   end Begin_Typed_Contract;
   procedure End_Contract
     (Buffer : in out String; P : in out State; Status : in out Status_Type) is
   begin
      Close (Buffer, P, Status);
      Close (Buffer, P, Status);
   end End_Contract;

   procedure Begin_Type
     (Name, Base : String;
      Buffer     : in out String;
      P          : in out State;
      Status     : in out Status_Type;
      Annotation : String := "") is
   begin
      Open (Buffer, P, Struct_Kind, Status, Annotation_1 => "type");
      Symbol_Value (Buffer, P, Name, Status, "name");
      Symbol_Value (Buffer, P, Base, Status, "type");
      if Annotation'Length > 0 then
         Open
           (Buffer, P, List_Kind, Status, "annotations", "closed", "required");
         Symbol_Value (Buffer, P, Annotation, Status);
         Close (Buffer, P, Status);
      end if;
   end Begin_Type;
   procedure Begin_Fields
     (Buffer : in out String; P : in out State; Status : in out Status_Type) is
   begin
      Open (Buffer, P, Struct_Kind, Status, "field_names", "distinct");
      Symbol_Value (Buffer, P, "symbol", Status, "type");
      Close (Buffer, P, Status);
      Open (Buffer, P, Struct_Kind, Status, "fields", "closed");
   end Begin_Fields;
   procedure Field
     (Name, Value_Type : String;
      Buffer           : in out String;
      P                : in out State;
      Status           : in out Status_Type;
      Optional         : Boolean := False;
      Nonnegative      : Boolean := False) is
   begin
      Open (Buffer, P, Struct_Kind, Status, Name);
      Symbol_Value (Buffer, P, Value_Type, Status, "type");
      Symbol_Value
        (Buffer,
         P,
         (if Optional then "optional" else "required"),
         Status,
         "occurs");
      if Nonnegative then
         Open (Buffer, P, List_Kind, Status, "valid_values", "range");
         Unsigned_Value (Buffer, P, 0, Status);
         Symbol_Value (Buffer, P, "max", Status);
         Close (Buffer, P, Status);
      end if;
      Close (Buffer, P, Status);
   end Field;
   procedure Stream_Type
     (Name, Element : String;
      Buffer        : in out String;
      P             : in out State;
      Status        : in out Status_Type) is
   begin
      Begin_Type (Name, "document", Buffer, P, Status);
      Symbol_Value (Buffer, P, Element, Status, "element");
      Close (Buffer, P, Status);
   end Stream_Type;
end Command_Protocol;
