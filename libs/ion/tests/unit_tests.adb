with Ion.Binary;
with Ion.Documents;
with Ion.Builders;
with Ion.Buffers;
with Ion.Numbers;
with Ion.Reader;
with Ion.Symbols;
with Ion.Text;
with Test_Checks;

procedure Unit_Tests is
   use Ion;
   use Test_Checks;
   use type Documents.Error_Kind;
   Buffer : String (11 .. 110) := [others => ' '];
   Empty  : String (1 .. 0);
   Used   : Natural := 0;
   Status : Status_Type := OK;
   P      : Reader.State;
   E      : Binary.Event;
   T      : Text.State;
   A      : Annotation_Array := [1 => 4, others => 0];
   SID    : Symbol_ID;
   Other  : Reader.State;
   Build  : Builders.State;
begin
   Start ("ion units");
   declare
      Shifted : constant String (21 .. 31) :=
        Version_Marker
        & [Character'Val (16#e6#),
           Character'Val (16#81#),
           Character'Val (16#84#),
           Character'Val (16#d3#),
           Character'Val (16#84#),
           Character'Val (16#81#),
           'a'];
   begin
      Binary.Validate (Shifted, Status);
      Check (Status = OK, "non-one-based annotated struct with a field");
      Binary.Validate (Shifted (21 .. 30), Status);
      Check (Status /= OK, "truncated non-one-based container");
      Status := OK;
   end;
   Buffers.Append (Buffer, Used, "abc", Status);
   Check (Used = 3 and Buffer (11 .. 13) = "abc", "non-one-based append");
   Buffers.Append (Buffer, Used, String'(1 .. 100 => 'x'), Status);
   Check
     (Status = Resource_Limit and Used = 3, "append is atomic on overflow");
   Status := OK;
   Binary.Write (String_Kind, "hello", Buffer, Used, Status);
   Check (Status = OK and Used = 9, "string writer");
   Used := 0;
   Binary.Write (Int_Kind, "", Buffer, Used, Status, Negative => True);
   Check (Status = Invalid_Data and Used = 0, "reject negative integer zero");
   Status := OK;
   Binary.Write (String_Kind, "", Empty, Used, Status);
   Check (Status = Resource_Limit and Used = 0, "empty writer buffer");
   Status := OK;
   Binary.Annotate (A, 0, "", Buffer, Used, Status);
   Check (Status = Invalid_Data, "empty annotation sequence");
   Status := OK;
   Numbers.Image
     ([Character'Val (255), Character'Val (255)],
      8,
      False,
      Buffer,
      Used,
      Status);
   Check
     (Status = OK and Used = 5 and Buffer (11 .. 15) = "65535",
      "magnitude image");
   Symbols.Add (P.Symbol_Table, "field", True, Status);
   Check (Symbols.Text (P.Symbol_Table, 10) = "field", "local symbol");
   Symbols.Add (P.Symbol_Table, "", False, Status);
   Check
     (Symbols.Exists (P.Symbol_Table, 11)
      and not Symbols.Known (P.Symbol_Table, 11),
      "unknown local slot");
   Reader.Next (Version_Marker, P, E, Status);
   Check
     (Status = End_Stream and P.Symbol_Table.Count = 0,
      "version resets symbols");
   Reader.Refill (P);
   Reader.Next ([Character'Val (16#20#)], P, E, Status);
   Check (Status = OK and E.Value_Kind = Int_Kind, "refill retains version");
   Used := 0;
   Text.Write_Event
     ([Character'Val (16#20#)], E, P.Symbol_Table, T, Buffer, Used, Status);
   Check
     (Status = OK and Used = 2 and Buffer (11) = '0', "render integer zero");
   Status := OK;
   Used := 0;
   Text.Quoted ([Character'Val (27), 'a'], '"', Buffer, Used, Status);
   Check
     (Status = OK and Slice (Buffer, 0, Used) = """\x1ba""",
      "escape terminal controls");
   Check (Slice ("", 0, 0) = "", "empty slice");
   Status := OK;
   Symbols.Intern (P.Symbol_Table, "name", SID, Status);
   Check (SID = 4 and P.Symbol_Table.Count = 0, "intern system symbol first");
   Symbols.Intern (P.Symbol_Table, "field", SID, Status);
   Symbols.Intern (P.Symbol_Table, "field", SID, Status);
   Check (SID = 10 and P.Symbol_Table.Count = 1, "intern reuses first SID");
   Used := 0;
   Buffers.Append (Buffer, Used, Version_Marker, Status);
   Symbols.Write_Table (P.Symbol_Table, Buffer, Used, Status);
   Reader.Next (Slice (Buffer, 0, Used), Other, E, Status);
   Check
     (Status = End_Stream and Symbols.Text (Other.Symbol_Table, 10) = "field",
      "symbol table writer and reader agree");
   Status := OK;
   Symbols.Intern (P.Symbol_Table, [Character'Val (255)], SID, Status);
   Check
     (Status = Invalid_UTF8 and P.Symbol_Table.Count = 1,
      "intern validates UTF-8");
   Status := OK;
   Builders.Open (Buffer, Build, Struct_Kind, Status);
   Builders.Open (Buffer, Build, List_Kind, Status, "items", "a", "b");
   Builders.Unsigned_Value (Buffer, Build, Word'Last, Status);
   Builders.Boolean_Value (Buffer, Build, True, Status);
   Builders.Blob_Value (Buffer, Build, [Character'Val (255)], Status);
   Builders.Close (Buffer, Build, Status);
   Builders.String_Value (Buffer, Build, "empty name", Status);
   Builders.Close (Buffer, Build, Status);
   Check
     (Status = OK and Build.Depth = 0,
      "nested builder with annotations and empty field");
   declare
      Count : constant Natural := Build.Table.Count;
   begin
      Builders.Clear (Build);
      Check
        (Build.Used = 0 and Build.Depth = 0 and Build.Table.Count = Count,
         "clear retains the symbol context");
   end;
   Builders.Close (Buffer, Build, Status);
   Check (Status = Invalid_Data, "reject closing an unopened container");
   for Capacity in 0 .. 16 loop
      declare
         Tiny : String (1 .. Capacity) := [others => ' '];
      begin
         Builders.Clear (Build);
         Status := OK;
         Builders.Open (Tiny, Build, Struct_Kind, Status);
         Builders.String_Value
           (Tiny, Build, "a value longer than sixteen bytes", Status, "field");
         Builders.Close (Tiny, Build, Status);
         Check
           (Status = Resource_Limit and Builders.Valid (Build, Tiny'Length),
            "small builder buffers fail safely");
      end;
   end loop;
   declare
      Source_Table : Symbols.Table;
      Doc, Copied  : Documents.Document;
      Target       : Builders.State;
      Source       : String (11 .. 110) := [others => ' '];
      Output       : String (21 .. 1020) := [others => ' '];
      Count        : Natural := 0;
      Event        : Binary.Event;
      Names        : Annotation_Array := [others => 10];
      Payload      : constant String :=
        [Character'Val (16#71#), Character'Val (10)];
      Duplicate    : constant String (17 .. 22) :=
        [Character'Val (16#d5#),
         Character'Val (16#8a#),
         Character'Val (16#20#),
         Character'Val (16#8b#),
         Character'Val (16#21#),
         Character'Val (1)];
   begin
      Status := OK;
      Symbols.Add (Source_Table, "x", True, Status);
      Symbols.Add (Source_Table, "x", True, Status);
      Documents.Read (Duplicate, Source_Table, Doc, Status);
      Check
        (Status = OK and Doc.Count = 3,
         "general index retains duplicate fields");
      Documents.Read
        (Duplicate, Source_Table, Doc, Status, Unique_Fields => True);
      Check
        (Status = Invalid_Data and Doc.Error = Documents.Duplicate_Field,
         "typed profile compares duplicate text across distinct SIDs");
      Symbols.Reset (Source_Table);
      Status := OK;
      Symbols.Add (Source_Table, "", False, Status);
      Documents.Read
        (Duplicate, Source_Table, Doc, Status, Unique_Fields => True);
      Check
        (Status = Invalid_Data and Doc.Error = Documents.Unknown_Field,
         "typed profile rejects unknown field text");
      Status := OK;
      Binary.Annotate (Names, Max_Annotations, Payload, Source, Count, Status);
      Documents.Read
        (Source (11 .. 10 + Count),
         Source_Table,
         Doc,
         Status,
         Unique_Fields => True);
      Check
        (Status = OK
         and Doc.Nodes (1).Value.Annotation_Count = Max_Annotations,
         "index keeps all annotations and unknown symbol values");
      Symbols.Intern (Target.Table, "different", SID, Status);
      Builders.Open (Output, Target, Struct_Kind, Status);
      Documents.Copy_Value
        (Source (11 .. 10 + Count),
         Doc,
         1,
         Source_Table,
         Output,
         Target,
         Status,
         "value");
      Builders.Close (Output, Target, Status);
      Documents.Read
        (Output (21 .. 20 + Target.Used),
         Target.Table,
         Copied,
         Status,
         Unique_Fields => True);
      Check
        (Status = OK and Copied.Count = 2,
         "copy into a different symbol context");
      Event := Copied.Nodes (2).Value;
      Check
        (Event.Annotation_Count = Max_Annotations
         and (for all J in 1 .. Max_Annotations => Event.Annotations (J) = 11)
         and Slice (Output (21 .. 20 + Target.Used), Event.First, Event.Length)
             = [Character'Val (11)]
         and not Symbols.Known (Target.Table, 11),
         "copy remaps every unknown annotation and symbol without inventing text");
   end;
   Report;
end Unit_Tests;
