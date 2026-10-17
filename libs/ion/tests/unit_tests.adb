with Ion.Binary;
with Ion.Buffers;
with Ion.Numbers;
with Ion.Reader;
with Ion.Symbols;
with Ion.Text;
with Test_Checks;

procedure Unit_Tests is
   use Ion;
   use Test_Checks;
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
begin
   Start ("ion units");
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
   Report;
end Unit_Tests;
