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
   function Record_Name (Metadata : Boolean) return String
   is (if Metadata
       then "filesystem_entry_metadata_v1"
       else "filesystem_entry_v1");
   procedure Encode
     (Path                 : String;
      Kind                 : Entry_Kind;
      Metadata, Size_Known : Boolean;
      Size                 : Word;
      Buffer               : in out String;
      P                    : in out State;
      Status               : in out Status_Type) is
   begin
      Open
        (Buffer,
         P,
         Struct_Kind,
         Status,
         Annotation_1 => Record_Name (Metadata));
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
      Close (Buffer, P, Status);
   end Encode;
   procedure Describe
     (Metadata : Boolean;
      Buffer   : in out String;
      P        : in out State;
      Status   : in out Status_Type)
   is
      use Command_Protocol;
   begin
      Begin_Contract ("files", False, False, True, Buffer, P, Status);
      Begin_Type ("filesystem_path_v1", "struct", Buffer, P, Status);
      Begin_Fields (Buffer, P, Status);
      Field ("raw", "blob", Buffer, P, Status);
      Field ("text", "string", Buffer, P, Status, Optional => True);
      Close (Buffer, P, Status);
      Close (Buffer, P, Status);
      Begin_Type
        (Record_Name (Metadata),
         "struct",
         Buffer,
         P,
         Status,
         Annotation => Record_Name (Metadata));
      Begin_Fields (Buffer, P, Status);
      Field ("path", "filesystem_path_v1", Buffer, P, Status);
      Open (Buffer, P, Struct_Kind, Status, "kind");
      Symbol_Value (Buffer, P, "symbol", Status, "type");
      Symbol_Value (Buffer, P, "required", Status, "occurs");
      Open (Buffer, P, List_Kind, Status, "valid_values");
      for K in Entry_Kind loop
         pragma Loop_Invariant (Valid (P, Buffer'Length));
         Symbol_Value (Buffer, P, Kind_Name (K), Status);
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
      Close (Buffer, P, Status);
      Close (Buffer, P, Status);
      Stream_Type ("output", Record_Name (Metadata), Buffer, P, Status);
      End_Contract (Buffer, P, Status);
   end Describe;
end Files_Records;
