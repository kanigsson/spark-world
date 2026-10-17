with Ore;

package Ion
  with Pure, SPARK_Mode
is
   subtype Octet is Natural range 0 .. 255;
   subtype Word is Ore.Word64;
   Max_Depth        : constant := 128;
   Max_Annotations  : constant := 32;
   Max_Symbols      : constant := 4096;
   Max_Symbol_Bytes : constant := 262_144;
   --  Limits on bookkeeping, not numeric precision. Buffers are caller-owned.
   type Status_Type is
     (OK,
      Need_Input,
      End_Stream,
      Invalid_Data,
      Invalid_UTF8,
      Resource_Limit,
      Unsupported_Version,
      Missing_Symbol_Table);
   type Kind is
     (Null_Kind,
      Bool_Kind,
      Int_Kind,
      Float_Kind,
      Decimal_Kind,
      Timestamp_Kind,
      Symbol_Kind,
      String_Kind,
      Clob_Kind,
      Blob_Kind,
      List_Kind,
      Sexp_Kind,
      Struct_Kind);
   subtype Container_Kind is Kind range List_Kind .. Struct_Kind;
   subtype Symbol_ID is Natural;
   type Annotation_Array is array (1 .. Max_Annotations) of Symbol_ID;
   function Byte (S : String; Offset : Natural) return Octet
   is (Character'Pos (S (S'First + Offset)))
   with Pre => Offset < S'Length;
   function Slice (S : String; First, Length : Natural) return String
   is (if Length = 0
       then ""
       else S (S'First + First .. S'First + (First + Length - 1)))
   with
     Pre  => First <= S'Length and then Length <= S'Length - First,
     Post =>
       Slice'Result'Length = Length
       and then (if Length = 0
                 then Slice'Result'Last = 0
                 else Slice'Result'Last <= S'Last);
   Version_Marker   : constant String :=
     [Character'Val (16#E0#),
      Character'Val (1),
      Character'Val (0),
      Character'Val (16#EA#)];
end Ion;
