with Stream_Types;
with Command_Protocol;
with Unicode_Text.UTF_8;

package body Files_Records
  with SPARK_Mode
is
   use Ion.Builders;
   function Kind_Name (Value : Entry_Kind) return String
   is (case Value is
         when Regular_File => "file",
         when Directory    => "directory",
         when Symlink      => "symlink",
         when Special      => "special");
   function Record_Name
     (Metadata : Boolean; Tree : Boolean := False) return String
   is (if Tree
       then
         (if Metadata
          then "filesystem_tree_metadata_v1"
          else "filesystem_tree_v1")
       elsif Metadata
       then "filesystem_entry_metadata_v1"
       else "filesystem_entry_v1");
   procedure Open_Entry
     (Path                 : String;
      Kind                 : Entry_Kind;
      Metadata, Size_Known : Boolean;
      Size                 : Word;
      Buffer               : in out String;
      P                    : in out State;
      Status               : in out Status_Type;
      Tree                 : Boolean)
   with
     Pre  => Buffer'Last < Positive'Last and then Valid (P, Buffer'Length),
     Post => Valid (P, Buffer'Length)
   is
   begin
      Open
        (Buffer,
         P,
         Struct_Kind,
         Status,
         Annotation_1 => Record_Name (Metadata, Tree));
      Open (Buffer, P, Struct_Kind, Status, "path");
      Blob_Value (Buffer, P, Path, Status, "raw");
      if Unicode_Text.UTF_8.Is_Valid_UTF_8 (Path) then
         String_Value (Buffer, P, Path, Status, "text");
      end if;
      Close (Buffer, P, Status);
      Symbol_Value (Buffer, P, Kind_Name (Kind), Status, "kind");
      if Metadata and Size_Known and Kind = Regular_File then
         Unsigned_Value (Buffer, P, Size, Status, "size");
      end if;
   end Open_Entry;
   procedure Encode
     (Path                 : String;
      Kind                 : Entry_Kind;
      Metadata, Size_Known : Boolean;
      Size                 : Word;
      Buffer               : in out String;
      P                    : in out State;
      Status               : in out Status_Type) is
   begin
      Open_Entry
        (Path, Kind, Metadata, Size_Known, Size, Buffer, P, Status, False);
      Close (Buffer, P, Status);
   end Encode;
   procedure Open_Node
     (Path                 : String;
      Kind                 : Entry_Kind;
      Metadata, Size_Known : Boolean;
      Size                 : Word;
      Buffer               : in out String;
      P                    : in out State;
      Status               : in out Status_Type) is
   begin
      Open_Entry
        (Path, Kind, Metadata, Size_Known, Size, Buffer, P, Status, True);
      if Kind = Directory then
         Open (Buffer, P, List_Kind, Status, "children");
      end if;
   end Open_Node;
   procedure Close_Node
     (Kind     : Entry_Kind;
      Complete : Boolean;
      Buffer   : in out String;
      P        : in out State;
      Status   : in out Status_Type) is
   begin
      if Kind = Directory then
         Close (Buffer, P, Status);
         Boolean_Value (Buffer, P, Complete, Status, "complete");
      end if;
      Close (Buffer, P, Status);
   end Close_Node;
   procedure Signature
     (Metadata, Tree : Boolean;
      A              : in out Stream_Types.Arena;
      S              : out Stream_Types.Scheme;
      Status         : in out Status_Type)
   is
      use Stream_Types;
      Path, Entry_Record, Value, Alias : Type_ID;
   begin
      New_Type (A, Record_Type, Path, Status);
      New_Type (A, Blob_Type, Value, Status);
      Add_Field (A, Path, "raw", Value, Status);
      New_Type (A, String_Type, Value, Status);
      Add_Field (A, Path, "text", Value, Status, Optional);
      New_Type (A, Record_Type, Entry_Record, Status);
      Add_Field (A, Entry_Record, "path", Path, Status);
      New_Type (A, Symbol_Type, Value, Status);
      Add_Field (A, Entry_Record, "kind", Value, Status);
      if Metadata then
         New_Type (A, Int_Type, Value, Status);
         Add_Field (A, Entry_Record, "size", Value, Status, Optional);
      end if;
      S := (Input => 0, Output => Entry_Record);
      if Tree then
         New_Type
           (A,
            Named_Type,
            Alias,
            Status,
            Child => Entry_Record,
            Name  => Record_Name (Metadata, True));
         New_Type (A, List_Type, Value, Status, Child => Alias);
         Add_Field (A, Entry_Record, "children", Value, Status, Optional);
         New_Type (A, Bool_Type, Value, Status);
         Add_Field (A, Entry_Record, "complete", Value, Status, Optional);
         S.Output := Alias;
      end if;
   end Signature;
   procedure Describe
     (Metadata, Tree : Boolean;
      Buffer         : in out String;
      P              : in out State;
      Status         : in out Status_Type)
   is
      use Command_Protocol;
      Types : Stream_Types.Arena;
      Sig   : Stream_Types.Scheme;
   begin
      Signature (Metadata, Tree, Types, Sig, Status);
      Begin_Typed_Contract
        ("ion-files", False, False, True, Types, Sig, Buffer, P, Status);
      Begin_Type ("filesystem_path_v1", "struct", Buffer, P, Status);
      Begin_Fields (Buffer, P, Status);
      Field ("raw", "blob", Buffer, P, Status);
      Field ("text", "string", Buffer, P, Status, Optional => True);
      Close (Buffer, P, Status);
      Close (Buffer, P, Status);
      --  Directory and leaf alternatives make children/complete mandatory
      --  only for directories. The list's element type refers back to the
      --  node union; recursive schemas describe the actual nested values.
      for Directory_Case in Boolean loop
         pragma Loop_Invariant (Valid (P, Buffer'Length));
         exit when not Tree and Directory_Case;
         Begin_Type
           ((if Tree
             then (if Directory_Case then "tree_directory" else "tree_leaf")
             else Record_Name (Metadata)),
            "struct",
            Buffer,
            P,
            Status,
            Annotation => Record_Name (Metadata, Tree));
         Begin_Fields (Buffer, P, Status);
         Field ("path", "filesystem_path_v1", Buffer, P, Status);
         Open (Buffer, P, Struct_Kind, Status, "kind");
         Symbol_Value (Buffer, P, "symbol", Status, "type");
         Symbol_Value (Buffer, P, "required", Status, "occurs");
         Open (Buffer, P, List_Kind, Status, "valid_values");
         for K in Entry_Kind loop
            pragma Loop_Invariant (Valid (P, Buffer'Length));
            if not Tree or else (K = Directory) = Directory_Case then
               Symbol_Value (Buffer, P, Kind_Name (K), Status);
            end if;
         end loop;
         Close (Buffer, P, Status);
         Close (Buffer, P, Status);
         if Metadata then
            Field
              ("size",
               "int",
               Buffer,
               P,
               Status,
               Optional    => True,
               Nonnegative => True);
         end if;
         if Tree and Directory_Case then
            Open (Buffer, P, Struct_Kind, Status, "children");
            Symbol_Value (Buffer, P, "list", Status, "type");
            Symbol_Value (Buffer, P, "required", Status, "occurs");
            Symbol_Value
              (Buffer, P, Record_Name (Metadata, True), Status, "element");
            Close (Buffer, P, Status);
            Field ("complete", "bool", Buffer, P, Status);
         end if;
         Close (Buffer, P, Status);
         Close (Buffer, P, Status);
      end loop;
      if Tree then
         Begin_Type
           (Record_Name (Metadata, True), "struct", Buffer, P, Status);
         Open (Buffer, P, List_Kind, Status, "one_of");
         Symbol_Value (Buffer, P, "tree_directory", Status);
         Symbol_Value (Buffer, P, "tree_leaf", Status);
         Close (Buffer, P, Status);
         Close (Buffer, P, Status);
      end if;
      Stream_Type ("output", Record_Name (Metadata, Tree), Buffer, P, Status);
      End_Contract (Buffer, P, Status);
   end Describe;
end Files_Records;
